import { CallHandler, ExecutionContext, Injectable, NestInterceptor } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { Observable } from 'rxjs';
import { mergeMap } from 'rxjs/operators';
import { PrismaService } from '../database/prisma.service';

@Injectable()
export class AuditInterceptor implements NestInterceptor {
  constructor(private readonly prisma: PrismaService) {}

  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    const request = context.switchToHttp().getRequest();
    const method = String(request.method ?? 'GET').toUpperCase();
    if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) return next.handle();

    return next.handle().pipe(mergeMap(async (response) => {
      const user = request.user;
      if (user?.userId) {
        const routePath = request.route?.path ?? request.originalUrl ?? request.url ?? '';
        const body = request.body && typeof request.body === 'object' ? request.body : {};
        const auditData = {
          method,
          path: String(routePath),
          bodyFields: Object.keys(body).filter((key) => !/password|secret|token|credential|api.?key/i.test(key)),
        } as Prisma.InputJsonObject;

        try {
          await this.prisma.auditLogs.create({
            data: {
              tenantId: user.tenantId,
              userId: user.userId,
              action: method,
              entityType: String(routePath).split('/')[1] || 'API',
              entityId: request.params?.id ? String(request.params.id) : undefined,
              ipAddress: request.ip,
              userAgent: request.headers?.['user-agent'],
              data: auditData,
            },
          });
        } catch {
          // Audit storage failure must not turn a successful business request into a failed response.
        }
      }
      return response;
    }));
  }
}
