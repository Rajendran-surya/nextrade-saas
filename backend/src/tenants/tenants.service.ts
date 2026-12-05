import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../database/prisma.service';

@Injectable()
export class TenantsService {
  constructor(private prisma: PrismaService) {}

  findAll() {
    return this.prisma.tenants.findMany({ orderBy: { name: 'asc' } });
  }

  async findOne(id: string) {
    const tenant = await this.prisma.tenants.findUnique({ where: { id } });
    if (!tenant) throw new NotFoundException('Tenant not found');
    return tenant;
  }

  findBySlug(slug: string) {
    return this.prisma.tenants.findUnique({ where: { slug } });
  }

  async create(data: any) {
    const name = String(data.name ?? '').trim();
    const slug = String(data.slug ?? '').trim().toLowerCase();
    if (!name || !slug) throw new ConflictException('Tenant name and slug are required');
    const existing = await this.prisma.tenants.findUnique({ where: { slug } });
    if (existing) throw new ConflictException('Tenant slug already exists');
    return this.prisma.tenants.create({ data: { name, slug, status: data.status ?? 'ACTIVE' } });
  }

  async update(id: string, data: any) {
    await this.findOne(id);
    const updateData: any = {};
    if (data.name !== undefined) updateData.name = String(data.name).trim();
    if (data.slug !== undefined) updateData.slug = String(data.slug).trim().toLowerCase();
    if (data.status !== undefined) updateData.status = data.status;
    return this.prisma.tenants.update({ where: { id }, data: updateData });
  }

  async remove(id: string) {
    await this.findOne(id);
    return this.prisma.tenants.update({ where: { id }, data: { status: 'INACTIVE' } });
  }
}
