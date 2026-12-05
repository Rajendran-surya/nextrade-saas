import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class FormsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.appForms.findMany({
      where: { tenantId, deletedAt: null },
      include: { fields: true, actions: true },
      orderBy: { name: 'asc' },
    });
  }

  findOne(id: string) {
    return this.prisma.appForms.findUnique({ where: { id }, include: { fields: true, actions: true } });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.appForms.findFirst({ where: { code: data.code, tenantId } });
    if (existing) throw new ConflictException('Form code already exists');
    return this.prisma.appForms.create({ data: { ...data, tenantId } });
  }

  async update(id: string, data: any) {
    return this.prisma.appForms.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.appForms.update({ where: { id }, data: { deletedAt: new Date(), isEnabled: false } });
  }
}