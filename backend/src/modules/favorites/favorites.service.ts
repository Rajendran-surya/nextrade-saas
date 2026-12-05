import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class FavoritesService {
  constructor(private prisma: PrismaService) {}

  findAll(userId: string, tenantId: string) {
    return this.prisma.userFavorites.findMany({
      where: { userId, tenantId },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  async upsert(data: any, userId: string, tenantId: string) {
    const existing = await this.prisma.userFavorites.findFirst({
      where: { userId, tenantId, referenceType: data.type, referenceId: data.id },
    });
    if (existing) return existing;
    return this.prisma.userFavorites.create({
      data: { userId, tenantId, referenceType: data.type, referenceId: data.id },
    });
  }

  remove(userId: string, referenceType: string, referenceId: string) {
    return this.prisma.userFavorites.deleteMany({
      where: { userId, referenceType, referenceId },
    });
  }
}