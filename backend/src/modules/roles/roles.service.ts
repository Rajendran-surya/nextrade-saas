import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class RolesService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.roles.findMany({
      where: { tenantId },
      include: { rolePermissions: { include: { permission: true } } },
      orderBy: { name: 'asc' },
    });
  }

  async findOne(id: string, tenantId: string) {
    const role = await this.prisma.roles.findFirst({
      where: { id, tenantId },
      include: { rolePermissions: { include: { permission: true } } },
    });
    if (!role) throw new NotFoundException('Role not found');
    return role;
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.roles.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Role code already exists');
    return this.prisma.roles.create({
      data: { name: data.name, code: data.code, tenantId },
    });
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.roles.update({
      where: { id },
      data: {
        ...(data.name !== undefined ? { name: data.name } : {}),
        ...(data.code !== undefined ? { code: data.code } : {}),
      },
    });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.roles.delete({ where: { id } });
  }

  async grantPermission(roleId: string, permissionId: string, tenantId: string) {
    const role = await this.prisma.roles.findFirst({ where: { id: roleId, tenantId } });
    if (!role) throw new NotFoundException('Role not found in tenant');

    const permission = await this.prisma.permissions.findFirst({
      where: { id: permissionId, OR: [{ tenantId }, { tenantId: null }] },
    });
    if (!permission) throw new NotFoundException('Permission not found');

    return this.prisma.rolePermissions.upsert({
      where: { roleId_permissionId: { roleId, permissionId } },
      update: {},
      create: { roleId, permissionId },
    });
  }

  async revokePermission(roleId: string, permissionId: string, tenantId: string) {
    await this.findOne(roleId, tenantId);
    const existing = await this.prisma.rolePermissions.findUnique({
      where: { roleId_permissionId: { roleId, permissionId } },
    });
    if (!existing) throw new NotFoundException('Role permission not found');
    return this.prisma.rolePermissions.delete({
      where: { roleId_permissionId: { roleId, permissionId } },
    });
  }

  findPermissions(tenantId: string) {
    return this.prisma.permissions.findMany({
      where: { OR: [{ tenantId }, { tenantId: null }] },
      orderBy: [{ moduleCode: 'asc' }, { name: 'asc' }],
    });
  }
}
