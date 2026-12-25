import {
  Controller, Post, Body, UseGuards, Request, Get, Headers
} from '@nestjs/common';
import { AuthService } from './auth.service';
import { JwtAuthGuard } from './guards/auth.guard';
import { LocalAuthGuard } from './guards/local-auth.guard';
import { Public } from './decorators/public.decorator';

@Controller('auth')
export class AuthController {
  constructor(private auth: AuthService) {}

  @Public()
  @UseGuards(LocalAuthGuard)
  @Post('login')
  login(@Request() req: any, @Body() body: any, @Headers('x-tenant-id') tenantSlug: string) {
    return this.auth.login(body.email, body.password, tenantSlug);
  }

  @Public()
  @Post('register')
  register(@Body() body: any) {
    return this.auth.register(body);
  }

  @Post('signup')
  signup(@Body() body: any) {
    return this.auth.register(body);
  }

  @Public()
  @Post('refresh')
  refresh(@Body() body: any) {
    return this.auth.refresh(body.refreshToken);
  }

  @Post('logout')
  logout(@Request() req: any) {
    return this.auth.logout(req.user.userId);
  }

  @UseGuards(JwtAuthGuard)
  @Get('risk-disclaimer/status')
  riskDisclaimerStatus(@Request() req: any) {
    return this.auth.getRiskDisclaimerStatus(req.user.userId);
  }

  @UseGuards(JwtAuthGuard)
  @Post('risk-disclaimer/accept')
  acceptRiskDisclaimer(@Request() req: any, @Headers('user-agent') userAgent?: string) {
    return this.auth.recordRiskDisclaimerAcceptance({
      userId: req.user.userId,
      tenantId: req.user.tenantId,
      ipAddress: req.ip,
      userAgent,
    });
  }

  @Get('me')
  @UseGuards(JwtAuthGuard)
  me(@Request() req: any) {
    return this.auth.getMe(req.user.userId, req.user.tenantId);
  }
}
