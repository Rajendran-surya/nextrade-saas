import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';
import { Permissions, PermissionsGuard } from '../../guards/permissions.guard';
import { StaticIpService } from './static-ip.service';

@Controller('static-ip')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class StaticIpController {
  constructor(private readonly service: StaticIpService) {}

  @Get('plans')
  @Permissions('broker-accounts:read')
  plans() {
    return this.service.getPlans();
  }

  @Get('servers')
  @Permissions('broker-accounts:read')
  servers(@CurrentUser() user: any) {
    return this.service.listServers(user.tenantId);
  }

  @Post('external')
  @Permissions('broker-accounts:create')
  registerExternalIp(
    @Body() body: { provider: string; publicIp?: string; publicIpv4?: string; publicIpv6?: string; ipFamily?: string; serviceReference?: string; notes?: string; proxyProtocol?: string; proxyHost?: string; proxyPort?: number; proxyUsername?: string; proxyPassword?: string },
    @CurrentUser() user: any,
  ) {
    return this.service.registerExternalIp(user.tenantId, body);
  }

  @Post('purchase-requests')
  @Permissions('broker-accounts:create')
  createPurchaseRequest(
    @Body() body: { planCode: string; phone: string },
    @CurrentUser() user: any,
  ) {
    return this.service.createPurchaseRequest(user.tenantId, user.userId, body);
  }

  @Patch('servers/:id/provision')
  @Permissions('broker-accounts:update')
  provision(
    @Param('id') id: string,
    @Body() body: { publicIpv4: string; externalOrderRef?: string; notes?: string },
    @CurrentUser() user: any,
  ) {
    return this.service.registerProvisionedServer(id, user.tenantId, body);
  }

  @Post('servers/:id/verify-ip')
  @Permissions('broker-accounts:update')
  verifyIp(
    @Param('id') id: string,
    @CurrentUser() user: any,
  ) {
    return this.service.verifyServerIp(id, user.tenantId);
  }

  @Post('servers/:id/verify-external')
  @Permissions('broker-accounts:update')
  verifyExternalIp(@Param('id') id:string,@CurrentUser() user:any) {
    return this.service.verifyExternalIp(id,user.tenantId);
  }

  @Post('servers/:id/assign')
  @Permissions('broker-accounts:update')
  assign(
    @Param('id') id: string,
    @Body() body: { brokerAccountId: string },
    @CurrentUser() user: any,
  ) {
    return this.service.assignServer(id, user.tenantId, body?.brokerAccountId);
  }

  @Delete('external/:id')
  @Permissions('broker-accounts:delete')
  deleteExternalIp(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.deleteExternalIp(id, user.tenantId);
  }

  @Delete('servers/:id/assignment')
  @Permissions('broker-accounts:update')
  unassign(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.unassignServer(id, user.tenantId);
  }

  @Delete('servers/:id')
  @Permissions('broker-accounts:delete')
  cancel(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.cancelRequest(id, user.tenantId);
  }
}
