import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class ModulesService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.appModules.findMany({
      where: { tenantId, deletedAt: null },
      include: { menus: true, pages: true },
      orderBy: { sortOrder: 'asc' },
    });
  }

  findOne(id: string) {
    return this.prisma.appModules.findUnique({ where: { id } });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.appModules.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Module code already exists');
    return this.prisma.appModules.create({ data: { ...data, tenantId } });
  }

  async update(id: string, data: any) {
    return this.prisma.appModules.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.appModules.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false } });
  }
}