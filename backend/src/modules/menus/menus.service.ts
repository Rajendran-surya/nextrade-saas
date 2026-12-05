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

  findOne(id: string) {
    return this.prisma.appMenus.findUnique({ where: { id } });
  }

  async create(data: any, tenantId: string) {
    return this.prisma.appMenus.create({ data: { ...data, tenantId } });
  }

  async update(id: string, data: any) {
    return this.prisma.appMenus.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.appMenus.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false, isVisible: false } });
  }
}