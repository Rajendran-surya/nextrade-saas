import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../database/prisma.service';

@Injectable()
export class TenantsService {
  constructor(private prisma: PrismaService) {}

  findAll() {
    return this.prisma.tenants.findMany();
  }

  findOne(id: string) {
    return this.prisma.tenants.findUnique({ where: { id } });
  }

  findBySlug(slug: string) {
    return this.prisma.tenants.findUnique({ where: { slug } });
  }

  create(data: any) {
    return this.prisma.tenants.create({ data });
  }

  update(id: string, data: any) {
    return this.prisma.tenants.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.tenants.update({ where: { id }, data: { status: 'INACTIVE' } });
  }
}