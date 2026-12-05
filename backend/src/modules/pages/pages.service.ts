import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class PagesService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.appPages.findMany({
      where: { tenantId, deletedAt: null },
      include: { components: true, forms: true },
      orderBy: { name: 'asc' },
    });
  }

  findOne(id: string) {
    return this.prisma.appPages.findUnique({ where: { id }, include: { components: true, forms: true } });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.appPages.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Page code already exists');
    return this.prisma.appPages.create({ data: { ...data, tenantId } });
  }

  async update(id: string, data: any) {
    return this.prisma.appPages.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.appPages.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false } });
  }
}