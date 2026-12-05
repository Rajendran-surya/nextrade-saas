import {
  Injectable,
  CanActivate,
  ExecutionContext,
  ForbiddenException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { PrismaService } from '../database/prisma.service';

export const PERMISSIONS_KEY = 'permissions';
export const Permissions = (...permissions: string[]) =>
  Reflect.metadata(PERMISSIONS_KEY, permissions);

@Injectable()
export class PermissionsGuard implements CanActivate {
  constructor(private reflector: Reflector, private prisma: PrismaService) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const required = this.reflector.get<string[]>(
      PERMISSIONS_KEY,
      ctx.getHandler(),
    );
    if (!required || required.length === 0) return true;

    const request = ctx.switchToHttp().getRequest();
    const user = request.user as { userId: string; tenantId: string } | null;
    if (!user) throw new ForbiddenException('No authenticated user');

    // Platform super administrators have global access. SaaS administrators remain
    // tenant-scoped and must hold the requested permission.
    const assignedRoles = await this.prisma.userRoles.findMany({
      where: { userId: user.userId, tenantId: user.tenantId },
      include: { role: { select: { code: true } } },
    });
    if (assignedRoles.some((assignment) => assignment.role.code === 'super_admin')) return true;

    const perms = await this.prisma.userPermissions.findMany({
      where: { userId: user.userId, tenantId: user.tenantId, granted: true },
      select: { permission: { select: { code: true } } },
    });
    const direct = new Set(perms.map((p) => p.permission.code));

    const userRoles = await this.prisma.userRoles.findMany({
      where: { userId: user.userId, tenantId: user.tenantId },
      include: {
        role: {
          include: {
            rolePermissions: { select: { permission: { select: { code: true } } } },
          },
        },
      },
    });
    const rolePerms = new Set(
      userRoles.flatMap((ur) =>
        ur.role.rolePermissions.map((rp) => rp.permission.code),
      ),
    );

    const all = new Set([...direct, ...rolePerms]);
    const missing = required.filter((p) => !all.has(p));
    if (missing.length > 0) {
      throw new ForbiddenException(`Missing permissions: ${missing.join(', ')}`);
    }
    return true;
  }
}