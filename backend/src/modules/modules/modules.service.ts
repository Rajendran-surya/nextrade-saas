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

  async findOne(id: string, tenantId: string) {
    const module = await this.prisma.appModules.findFirst({ where: { id, tenantId, deletedAt: null } });
    if (!module) throw new NotFoundException('Module not found');
    return module;
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.appModules.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Module code already exists');
    return this.prisma.appModules.create({ data: { name: data.name, code: data.code, description: data.description, route: data.route, icon: data.icon, isEnabled: data.isEnabled ?? true, sortOrder: data.sortOrder ?? 0, tenantId } });
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    const updateData: any = {};
    for (const key of ['name','code','description','route','icon','isEnabled','sortOrder']) if (data[key] !== undefined) updateData[key] = data[key];
    return this.prisma.appModules.update({ where: { id }, data: updateData });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.appModules.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false } });
  }
}