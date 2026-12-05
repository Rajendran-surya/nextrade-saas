import {
  Injectable,
  SetMetadata,
  CanActivate,
  ExecutionContext,
  ForbiddenException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { PrismaService } from '../database/prisma.service';

export const PERMISSIONS_KEY = 'permissions';
export const Permissions = (...permissions: string[]) =>
  SetMetadata(PERMISSIONS_KEY, permissions);

@Injectable()
export class PermissionsGuard implements CanActivate {
  constructor(private reflector: Reflector, private prisma: PrismaService) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const required = this.reflector.getAllAndOverride<string[]>(
      PERMISSIONS_KEY,
      [ctx.getHandler(), ctx.getClass()],
    );
    if (!required || required.length === 0) return true;

    const request = ctx.switchToHttp().getRequest();
    const user = request.user as {
      userId?: string;
      tenantId?: string;
    } | undefined;

    if (!user?.userId || !user.tenantId) {
      throw new ForbiddenException('Authenticated tenant context is required');
    }

    // Never trust role claims from a token alone. Resolve current role assignments
    // and permissions from the database on every protected request.
    const assignments = await this.prisma.userRoles.findMany({
      where: { userId: user.userId, tenantId: user.tenantId },
      include: { role: { select: { code: true } } },
    });

    if (assignments.some(({ role }) => role.code === 'super_admin')) {
      return true;
    }

    const [directPermissions, roleAssignments] = await Promise.all([
      this.prisma.userPermissions.findMany({
        where: {
          userId: user.userId,
          tenantId: user.tenantId,
          granted: true,
        },
        select: { permission: { select: { code: true } } },
      }),
      this.prisma.userRoles.findMany({
        where: { userId: user.userId, tenantId: user.tenantId },
        include: {
          role: {
            include: {
              rolePermissions: {
                select: { permission: { select: { code: true } } },
              },
            },
          },
        },
      }),
    ]);

    const granted = new Set<string>([
      ...directPermissions.map(({ permission }) => permission.code),
      ...roleAssignments.flatMap(({ role }) =>
        role.rolePermissions.map(({ permission }) => permission.code),
      ),
    ]);

    const missing = required.filter((permission) => !granted.has(permission));
    if (missing.length > 0) {
      throw new ForbiddenException(`Missing permissions: ${missing.join(', ')}`);
    }

    return true;
  }
}
