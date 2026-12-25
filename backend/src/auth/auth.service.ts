import { Injectable, UnauthorizedException, ConflictException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../database/prisma.service';
import * as bcrypt from 'bcryptjs';

export const CURRENT_RISK_DISCLAIMER_VERSION = '2026-12-07-v1';

export interface Tokens {
  accessToken: string;
  refreshToken: string;
}

@Injectable()
export class AuthService {
  constructor(private prisma: PrismaService, private jwt: JwtService) {}

  private orderedRoles(roleCodes: string[]): string[] {
    const priority = ['super_admin', 'saas_admin', 'trader', 'viewer'];
    return [...new Set(roleCodes)].sort((left, right) => {
      const leftRank = priority.indexOf(left);
      const rightRank = priority.indexOf(right);
      return (leftRank < 0 ? priority.length : leftRank) -
        (rightRank < 0 ? priority.length : rightRank) || left.localeCompare(right);
    });
  }

  async validateUser(email: string, password: string) {
    const user = await this.prisma.users.findUnique({ where: { email } });
    if (!user || !user.passwordHash || !(await bcrypt.compare(password, user.passwordHash))) {
      return null;
    }
    return user;
  }

  async login(email: string, password: string, tenantSlug?: string) {
    const user = await this.validateUser(email, password);
    if (!user || user.status !== 'ACTIVE') throw new UnauthorizedException('Invalid credentials or inactive account');

    const tenant = tenantSlug
      ? await this.prisma.tenants.findUnique({ where: { slug: tenantSlug } })
      : (user.tenantId ? await this.prisma.tenants.findUnique({ where: { id: user.tenantId } }) : null);
    if (tenantSlug && (!tenant || tenant.status !== 'ACTIVE')) {
      throw new UnauthorizedException('Workspace not found or inactive');
    }
    if (tenant && tenant.status !== 'ACTIVE') {
      throw new UnauthorizedException('Workspace is inactive');
    }
    if (tenantSlug && tenant && user.tenantId !== tenant.id) {
      throw new UnauthorizedException('This account does not belong to the selected workspace');
    }
    const tenantId = tenant?.id ?? user.tenantId ?? undefined;
    const assignments = await this.prisma.userRoles.findMany({
      where: { userId: user.id, ...(tenantId ? { tenantId } : {}) },
      include: { role: true },
    });
    const roles = this.orderedRoles(assignments.map((assignment) => assignment.role.code));
    const sessionUser = {
      id: user.id, email: user.email, firstName: user.firstName, lastName: user.lastName, profileImageUrl: user.profileImageUrl,
      name: [user.firstName, user.lastName].filter(Boolean).join(' '),
      tenantId, tenantSlug: tenant?.slug, roles, role: roles[0] ?? 'viewer',
    };
    const tokens = await this.issueTokens(user.id, user.email, tenantId, roles, sessionUser);
    return { ...tokens, user: sessionUser };
  }

  async register(dto: any) {
    const existing = await this.prisma.users.findUnique({ where: { email: dto.email } });
    if (existing) throw new ConflictException('Email already registered');

    const passwordHash = await bcrypt.hash(dto.password, 10);
    const user = await this.prisma.users.create({
      data: {
        email: dto.email,
        passwordHash,
        firstName: dto.firstName,
        lastName: dto.lastName,
      },
    });

    return { id: user.id, email: user.email };
  }

  async refresh(refreshToken: string) {
    try {
      const payload = this.jwt.verify(refreshToken) as { sub: string; email?: string; type?: string };
      if (payload.type !== 'refresh') throw new UnauthorizedException('Invalid refresh token');
      const user = await this.prisma.users.findUnique({ where: { id: payload.sub } });
      const session = await this.prisma.userSessions.findFirst({ where: { userId: payload.sub, refreshToken, isActive: true } });
      if (!user || user.status !== 'ACTIVE' || !session) throw new UnauthorizedException('Invalid refresh token');
      await this.prisma.userSessions.update({ where: { id: session.id }, data: { isActive: false, revokedAt: new Date() } });
      const assignments = await this.prisma.userRoles.findMany({ where: { userId: user.id, ...(session.tenantId ? { tenantId: session.tenantId } : {}) }, include: { role: true } });
      const roles = this.orderedRoles(assignments.map((assignment) => assignment.role.code));
      const tenant = session.tenantId ? await this.prisma.tenants.findUnique({ where: { id: session.tenantId } }) : null;
      if (tenant && tenant.status !== 'ACTIVE') throw new UnauthorizedException('Workspace is inactive');
      const sessionUser = { id: user.id, email: user.email, firstName: user.firstName, lastName: user.lastName, profileImageUrl: user.profileImageUrl, name: [user.firstName, user.lastName].filter(Boolean).join(' '), tenantId: session.tenantId ?? undefined, tenantSlug: tenant?.slug, roles, role: roles[0] ?? 'viewer' };
      const tokens = await this.issueTokens(user.id, user.email, session.tenantId ?? undefined, roles, sessionUser);
      return { ...tokens, user: sessionUser };
    } catch {
      throw new UnauthorizedException('Invalid refresh token');
    }
  }

  async getMe(userId: string, tenantId?: string) {
    const user = await this.prisma.users.findFirst({
      where: { id: userId, ...(tenantId ? { tenantId } : {}) },
      select: { id: true, email: true, firstName: true, lastName: true, profileImageUrl: true, tenantId: true, status: true },
    });
    if (!user || user.status !== 'ACTIVE') throw new UnauthorizedException('User session is no longer active');
    const assignments = await this.prisma.userRoles.findMany({
      where: { userId, ...(tenantId ? { tenantId } : {}) },
      include: { role: { select: { code: true } } },
    });
    const roles = this.orderedRoles(assignments.map((assignment) => assignment.role.code));
    return { ...user, name: [user.firstName, user.lastName].filter(Boolean).join(' '), roles, role: roles[0] ?? 'viewer' };
  }

  async getRiskDisclaimerStatus(userId: string) {
    const user = await this.prisma.users.findUnique({
      where: { id: userId },
      select: { id: true, status: true },
    });
    if (!user || user.status !== 'ACTIVE') {
      throw new UnauthorizedException('Active user session required');
    }
    const acceptance = await this.prisma.riskDisclaimerAcceptances.findFirst({
      where: { userId, disclaimerVersion: CURRENT_RISK_DISCLAIMER_VERSION },
      orderBy: { acceptedAt: 'desc' },
      select: { id: true, disclaimerVersion: true, acceptedAt: true },
    });
    return {
      accepted: Boolean(acceptance),
      required: !acceptance,
      disclaimerVersion: CURRENT_RISK_DISCLAIMER_VERSION,
      acceptedAt: acceptance?.acceptedAt ?? null,
    };
  }

  async recordRiskDisclaimerAcceptance(input: {
    userId: string;
    tenantId?: string;
    ipAddress?: string;
    userAgent?: string;
  }) {
    const user = await this.prisma.users.findUnique({
      where: { id: input.userId },
      select: { id: true, status: true, tenantId: true },
    });
    if (!user || user.status !== 'ACTIVE') {
      throw new UnauthorizedException('Active user session required');
    }
    const existing = await this.prisma.riskDisclaimerAcceptances.findFirst({
      where: { userId: user.id, disclaimerVersion: CURRENT_RISK_DISCLAIMER_VERSION },
      orderBy: { acceptedAt: 'desc' },
      select: { id: true, userId: true, tenantId: true, disclaimerVersion: true, acceptedAt: true, ipAddress: true, userAgent: true },
    });
    if (existing) return { saved: true, alreadyAccepted: true, acceptance: existing };

    // One persistent acknowledgement per user and disclaimer version.
    const acceptance = await this.prisma.riskDisclaimerAcceptances.create({
      data: {
        userId: user.id,
        tenantId: input.tenantId ?? user.tenantId ?? null,
        disclaimerVersion: CURRENT_RISK_DISCLAIMER_VERSION,
        ipAddress: input.ipAddress?.slice(0, 64),
        userAgent: input.userAgent?.slice(0, 512),
      },
      select: { id: true, userId: true, tenantId: true, disclaimerVersion: true, acceptedAt: true, ipAddress: true, userAgent: true },
    });
    return { saved: true, acceptance };
  }

  async logout(userId: string) {
    await this.prisma.userSessions.updateMany({
      where: { userId, isActive: true },
      data: { isActive: false, revokedAt: new Date() },
    });
    return { loggedOut: true };
  }

  async issueTokens(userId: string, email: string, tenantId?: string, roles: string[] = [], user?: any) {
    const orderedRoles = this.orderedRoles(roles);
    const payload = { sub: userId, email, tenantId, roles: orderedRoles, role: orderedRoles[0] ?? 'viewer', name: user?.name };
    const accessToken = this.jwt.sign(payload, { expiresIn: '15m' });
    const refreshToken = this.jwt.sign({ sub: userId, tenantId, type: 'refresh' }, { expiresIn: '7d' });
    await this.prisma.userSessions.create({
      data: { userId, tenantId, refreshToken, isActive: true },
    });
    return { accessToken, refreshToken };
  }
}
