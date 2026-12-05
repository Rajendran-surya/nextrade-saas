import { Injectable, NotFoundException, ConflictException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as bcrypt from 'bcryptjs';

const SAFE_USER_SELECT = {
  id: true,
  tenantId: true,
  email: true,
  firstName: true,
  lastName: true,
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

  findAll(tenantId: string) {
    return this.prisma.users.findMany({
      where: { tenantId },
      select: SAFE_USER_SELECT,
      orderBy: { email: 'asc' },
    });
  }

  async findOne(id: string, tenantId: string) {
    const user = await this.prisma.users.findFirst({
      where: { id, tenantId },
      select: SAFE_USER_SELECT,
    });
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.users.findUnique({ where: { email: data.email } });
    if (existing) throw new ConflictException('Email already exists');

    const role = data.roleCode
      ? await this.prisma.roles.findFirst({ where: { code: data.roleCode, OR: [{ tenantId }, { tenantId: null }] } })
      : null;
    if (data.roleCode && !role) throw new BadRequestException('Role code is not available in this tenant');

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

    if (role) {
      await this.prisma.userRoles.create({
        data: { userId: user.id, roleId: role.id, tenantId },
      });
    }
    return this.findOne(user.id, tenantId);
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    const role = data.roleCode
      ? await this.prisma.roles.findFirst({ where: { code: data.roleCode, OR: [{ tenantId }, { tenantId: null }] } })
      : null;
    if (data.roleCode && !role) throw new BadRequestException('Role code is not available in this tenant');

    const updateData: any = {};
    if (data.email !== undefined) updateData.email = data.email;
    if (data.firstName !== undefined) updateData.firstName = data.firstName;
    if (data.lastName !== undefined) updateData.lastName = data.lastName;
    if (data.status !== undefined) updateData.status = data.status;
    if (data.password) updateData.passwordHash = await bcrypt.hash(data.password, 10);

    await this.prisma.users.update({ where: { id }, data: updateData, select: SAFE_USER_SELECT });
    if (role) {
      await this.prisma.userRoles.upsert({
        where: { userId_roleId: { userId: id, roleId: role.id } },
        update: {},
        create: { userId: id, roleId: role.id, tenantId },
      });
    }
    return this.findOne(id, tenantId);
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.users.update({
      where: { id },
      data: { status: 'INACTIVE' },
      select: SAFE_USER_SELECT,
    });
  }

  async assignRole(userId: string, roleId: string, tenantId: string) {
    const user = await this.prisma.users.findFirst({ where: { id: userId, tenantId } });
    if (!user) throw new NotFoundException('User not found in tenant');
    const role = await this.prisma.roles.findFirst({ where: { id: roleId, OR: [{ tenantId }, { tenantId: null }] } });
    if (!role) throw new NotFoundException('Role not found in tenant');
    return this.prisma.userRoles.upsert({
      where: { userId_roleId: { userId, roleId } },
      update: {},
      create: { userId, roleId, tenantId },
    });
  }

  async removeRole(userId: string, roleId: string, tenantId: string) {
    const user = await this.prisma.users.findFirst({ where: { id: userId, tenantId } });
    if (!user) throw new NotFoundException('User not found in tenant');
    return this.prisma.userRoles.delete({
      where: { userId_roleId: { userId, roleId } },
    });
  }

  async getSessions(userId: string, tenantId: string) {
    await this.findOne(userId, tenantId);
    return this.prisma.userSessions.findMany({
      where: { userId, tenantId, isActive: true },
      orderBy: { createdAt: 'desc' },
      select: { id: true, userId: true, tenantId: true, isActive: true, createdAt: true, revokedAt: true },
    });
  }

  async revokeSession(sessionId: string, tenantId: string) {
    const id = Number.parseInt(sessionId, 10);
    if (!Number.isInteger(id)) throw new NotFoundException('Session not found');
    const session = await this.prisma.userSessions.findFirst({ where: { id, tenantId, isActive: true } });
    if (!session) throw new NotFoundException('Session not found');
    return this.prisma.userSessions.update({
      where: { id },
      data: { isActive: false, revokedAt: new Date() },
      select: { id: true, userId: true, tenantId: true, isActive: true, createdAt: true, revokedAt: true },
    });
  }
}
