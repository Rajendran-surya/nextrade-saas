import {
  ExceptionFilter,
  Catch,
  ArgumentsHost,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';

const SENSITIVE_KEY = /authorization|jwtToken|refreshToken|feedToken|accessToken|apiKey|privateKey|password|pin|totp|secret|clientcode/i;
const SAFE_DIAGNOSTIC_KEYS = [
  'broker', 'endpoint', 'method', 'httpStatus', 'errorCode',
  'transportError', 'brokerResponse', 'stage', 'symbol', 'exchange',
];

function redact(value: any): any {
  if (Array.isArray(value)) return value.map(redact);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, item]) =>
      SENSITIVE_KEY.test(key) ? [key, '[REDACTED]'] : [key, redact(item)]));
  }
  return value;
}

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger(HttpExceptionFilter.name);

  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse();
    const request = ctx.getRequest();
    const status = exception instanceof HttpException
      ? exception.getStatus()
      : HttpStatus.INTERNAL_SERVER_ERROR;
    const raw = exception instanceof HttpException ? exception.getResponse() : null;
    const payload = typeof raw === 'string' ? { message: raw } : (raw ?? {}) as Record<string, any>;
    const message = typeof payload.message === 'string'
      ? payload.message
      : Array.isArray(payload.message)
        ? payload.message.join('; ')
        : exception instanceof Error && !(exception instanceof HttpException)
          ? 'Internal server error'
          : 'Request failed';

    if (!(exception instanceof HttpException)) {
      this.logger.error(
        `Unhandled exception for ${request.method} ${request.url}: ${exception instanceof Error ? exception.stack ?? exception.message : String(exception)}`,
      );
    }

    // Preserve safe upstream diagnostics so broker failures are actionable.
    // Never return credentials, request headers, or unfiltered exception objects.
    const details: Record<string, any> = {};
    for (const key of SAFE_DIAGNOSTIC_KEYS) {
      if (payload[key] !== undefined && payload[key] !== null) details[key] = redact(payload[key]);
    }

    response.status(status).json({
      success: false,
      error: {
        code: status,
        message,
        ...(Object.keys(details).length ? { details } : {}),
      },
      timestamp: new Date().toISOString(),
      path: request.url,
    });
  }
}
