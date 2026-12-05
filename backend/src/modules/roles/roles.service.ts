import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class RolesService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.roles.findMany({
      where: { tenantId },
      include: { rolePermissions: { include: { permission: true } } },
    });
  }

  findOne(id: string) {
    return this.prisma.roles.findUnique({ where: { id }, include: { rolePermissions: { include: { permission: true } } } });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.roles.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Role code already exists');
    return this.prisma.roles.create({ data: { ...data, tenantId } });
  }

  async update(id: string, data: any) {
    return this.prisma.roles.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.roles.delete({ where: { id } });
  }

  async grantPermission(roleId: string, permissionId: string, tenantId: string) {
    const role = await this.prisma.roles.findUnique({ where: { id: roleId } });
    if (!role || role.tenantId !== tenantId) throw new NotFoundException('Role not found in tenant');
    return this.prisma.rolePermissions.create({ data: { roleId, permissionId, tenantId } });
  }

  async revokePermission(roleId: string, permissionId: string) {
    return this.prisma.rolePermissions.delete({ where: { roleId_permissionId: { roleId, permissionId } } });
  }

  findPermissions(tenantId: string) {
    return this.prisma.permissions.findMany({ where: { tenantId }, orderBy: { module: 'asc', name: 'asc' } });
  }
}