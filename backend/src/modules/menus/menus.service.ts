import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class MenusService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.appMenus.findMany({
      where: { tenantId, deletedAt: null },
      orderBy: [{ moduleId: 'asc' }, { order: 'asc' }],
    });
  }

  async findOne(id: string, tenantId: string) {
    const menu = await this.prisma.appMenus.findFirst({ where: { id, tenantId, deletedAt: null } });
    if (!menu) throw new NotFoundException('Menu not found');
    return menu;
  }

  async create(data: any, tenantId: string) {
    return this.prisma.appMenus.create({ data: { name: data.name, code: data.code, parentId: data.parentId, moduleId: data.moduleId, order: data.order ?? 0, route: data.route, icon: data.icon, isEnabled: data.isEnabled ?? true, isVisible: data.isVisible ?? true, sortOrder: data.sortOrder ?? 0, tenantId } });
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    const updateData: any = {};
    for (const key of ['name','code','parentId','moduleId','order','route','icon','isEnabled','isVisible','sortOrder']) if (data[key] !== undefined) updateData[key] = data[key];
    return this.prisma.appMenus.update({ where: { id }, data: updateData });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.appMenus.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false, isVisible: false } });
  }
}