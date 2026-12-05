import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as bcrypt from 'bcryptjs';

@Injectable()
export class UsersService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.users.findMany({
      where: { tenantId },
      select: {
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
      },
    });
  }

  findOne(id: string) {
    return this.prisma.users.findUnique({
      where: { id },
      select: {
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
      },
    });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.users.findUnique({ where: { email: data.email } });
    if (existing) throw new ConflictException('Email already exists');

    const passwordHash = data.password ? await bcrypt.hash(data.password, 10) : undefined;
    return this.prisma.users.create({
      data: {
        email: data.email,
        ...(passwordHash ? { passwordHash } : {}),
        firstName: data.firstName,
        lastName: data.lastName,
                status: data.status || 'ACTIVE',
        tenantId,
      },
    });
  }

  async update(id: string, data: any) {
    const updateData: any = { ...data };
    if (data.password) {
      updateData.passwordHash = await bcrypt.hash(data.password, 10);
      delete updateData.password;
    }
    return this.prisma.users.update({ where: { id }, data: updateData });
  }

  remove(id: string) {
    return this.prisma.users.update({ where: { id }, data: { status: 'INACTIVE' } });
  }

  async assignRole(userId: string, roleId: string, tenantId: string) {
    const user = await this.prisma.users.findUnique({ where: { id: userId } });
    if (!user || user.tenantId !== tenantId) throw new NotFoundException('User not found in tenant');
    return this.prisma.userRoles.create({
      data: { userId, roleId, tenantId },
    });
  }

  async removeRole(userId: string, roleId: string) {
    return this.prisma.userRoles.delete({ where: { userId_roleId: { userId, roleId } } });
  }

  async getSessions(userId: string) {
    return this.prisma.userSessions.findMany({ where: { userId, isActive: true }, orderBy: { createdAt: 'desc' } });
  }

  async revokeSession(sessionId: string) {
    return this.prisma.userSessions.update({ where: { id: parseInt(sessionId, 10) }, data: { isActive: false, revokedAt: new Date() } });
  }
}
