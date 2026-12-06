import { Injectable, NotFoundException, ConflictException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as bcrypt from 'bcryptjs';

const SAFE_USER_SELECT = {
  id: true,
  tenantId: true,
  email: true,
  firstName: true,
  lastName: true,
  profileImageUrl: true,
  status: true,
  userRoles: {
    select: {
      id: true,
      tenantId: true,
      role: { select: { id: true, name: true, code: true } },
    },
  },
} as const;

@Injectable()
export class UsersService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId?: string) {
    return this.prisma.users.findMany({
      where: tenantId ? { tenantId } : {},
      select: SAFE_USER_SELECT,
      orderBy: { email: 'asc' },
    });
  }

  async findOne(id: string, tenantId?: string) {
    const user = await this.prisma.users.findFirst({
      where: { id, ...(tenantId ? { tenantId } : {}) },
      select: SAFE_USER_SELECT,
    });
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async updateOwnProfile(id: string, tenantId: string, data: any) {
    const user = await this.findOne(id, tenantId);
    const firstName = data.firstName === undefined ? user.firstName : String(data.firstName).trim();
    const lastName = data.lastName === undefined ? user.lastName : String(data.lastName).trim();
    const profileImageUrl = data.profileImageUrl === undefined ? (user as any).profileImageUrl : String(data.profileImageUrl).trim();
    if (data.firstName !== undefined && !firstName) throw new BadRequestException('First name is required');
    if (profileImageUrl) {
      const isHttpsUrl = /^https:\/\//i.test(profileImageUrl);
      const isUploadedImage = /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$/i.test(profileImageUrl);
      if (!isHttpsUrl && !isUploadedImage) {
        throw new BadRequestException('Profile image must be an HTTPS URL or an uploaded PNG, JPG, or WebP image');
      }
      if (isUploadedImage && profileImageUrl.length > 1_450_000) {
        throw new BadRequestException('Profile image must be 1 MB or smaller');
      }
    }
    return this.prisma.users.update({
      where: { id },
      data: { firstName, lastName, profileImageUrl: profileImageUrl || null },
      select: SAFE_USER_SELECT,
    });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.users.findUnique({ where: { email: data.email } });
    if (existing) throw new ConflictException('Email already exists');
    if (!tenantId) throw new BadRequestException('Target tenant is required');

    const role = data.roleCode
      ? await this.prisma.roles.findFirst({ where: { code: data.roleCode, OR: [{ tenantId }, { tenantId: null }] } })
      : null;
    if (data.roleCode && !role) throw new BadRequestException('Role code is not available for the selected tenant');

    const passwordHash = data.password ? await bcrypt.hash(data.password, 10) : undefined;
    const user = await this.prisma.users.create({
      data: {
        email: data.email,
        ...(passwordHash ? { passwordHash } : {}),
        firstName: data.firstName,
        lastName: data.lastName,
        status: data.status || 'ACTIVE',
        tenantId,
      },
    });
    if (role) await this.prisma.userRoles.create({ data: { userId: user.id, roleId: role.id, tenantId } });
    return this.findOne(user.id, tenantId);
  }

  async update(id: string, data: any, tenantId?: string) {
    const existing = await this.findOne(id, tenantId);
    const targetTenantId = existing.tenantId;
    const role = data.roleCode
      ? await this.prisma.roles.findFirst({ where: { code: data.roleCode, OR: [{ tenantId: targetTenantId }, { tenantId: null }] } })
      : null;
    if (data.roleCode && !role) throw new BadRequestException('Role code is not available for this tenant');

    const updateData: any = {};
    if (data.email !== undefined) updateData.email = data.email;
    if (data.firstName !== undefined) updateData.firstName = data.firstName;
    if (data.lastName !== undefined) updateData.lastName = data.lastName;
    if (data.status !== undefined) updateData.status = data.status;
    if (data.password) updateData.passwordHash = await bcrypt.hash(data.password, 10);

    return this.prisma.$transaction(async (tx) => {
      await tx.users.update({ where: { id }, data: updateData, select: SAFE_USER_SELECT });

      // The Users form edits one primary role. Replace the tenant assignment instead
      // of silently retaining the previous role and its permissions.
      if (data.roleCode !== undefined) {
        await tx.userRoles.deleteMany({ where: { userId: id, tenantId: targetTenantId } });
        if (role) {
          await tx.userRoles.create({
            data: { userId: id, roleId: role.id, tenantId: targetTenantId },
          });
        }
      }

      return tx.users.findFirst({
        where: { id, ...(targetTenantId ? { tenantId: targetTenantId } : {}) },
        select: SAFE_USER_SELECT,
      });
    });
  }

  async remove(id: string, tenantId?: string) {
    const user = await this.findOne(id, tenantId);
    return this.prisma.users.update({
      where: { id },
      data: { status: 'INACTIVE' },
      select: SAFE_USER_SELECT,
    });
  }

  async assignRole(userId: string, roleId: string, tenantId?: string) {
    const user = await this.prisma.users.findFirst({ where: { id: userId, ...(tenantId ? { tenantId } : {}) } });
    if (!user) throw new NotFoundException('User not found');
    const role = await this.prisma.roles.findFirst({ where: { id: roleId, OR: [{ tenantId: user.tenantId }, { tenantId: null }] } });
    if (!role) throw new NotFoundException('Role not available for this user tenant');
    return this.prisma.userRoles.upsert({
      where: { userId_roleId: { userId, roleId } },
      update: {},
      create: { userId, roleId, tenantId: user.tenantId },
    });
  }

  async removeRole(userId: string, roleId: string, tenantId?: string) {
    const user = await this.prisma.users.findFirst({ where: { id: userId, ...(tenantId ? { tenantId } : {}) } });
    if (!user) throw new NotFoundException('User not found');
    return this.prisma.userRoles.delete({ where: { userId_roleId: { userId, roleId } } });
  }

  async getSessions(userId: string, tenantId?: string) {
    const user = await this.findOne(userId, tenantId);
    return this.prisma.userSessions.findMany({
      where: { userId, tenantId: user.tenantId, isActive: true },
      orderBy: { createdAt: 'desc' },
      select: { id: true, userId: true, tenantId: true, isActive: true, createdAt: true, revokedAt: true },
    });
  }

  async revokeSession(sessionId: string, tenantId?: string) {
    const id = Number.parseInt(sessionId, 10);
    if (!Number.isInteger(id)) throw new NotFoundException('Session not found');
    const session = await this.prisma.userSessions.findFirst({ where: { id, ...(tenantId ? { tenantId } : {}), isActive: true } });
    if (!session) throw new NotFoundException('Session not found');
    return this.prisma.userSessions.update({
      where: { id },
      data: { isActive: false, revokedAt: new Date() },
      select: { id: true, userId: true, tenantId: true, isActive: true, createdAt: true, revokedAt: true },
    });
  }
}
