import { Controller, Get, Param, Patch, UseGuards, Query } from '@nestjs/common';
import { ExecutionsService } from './executions.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('executions')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class ExecutionsController {
  constructor(private service: ExecutionsService) {}

  @Get()
  @Permissions('trades:execute')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(tenantId || user.tenantId);
  }

  @Get('orders')
  @Permissions('orders:read')
  orders(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.getOrders(tenantId || user.tenantId);
  }

  @Get(':id')
  @Permissions('trades:execute')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Patch(':id/status')
  @Permissions('trades:execute')
  status(@Param('id') id: string, @Query('status') status: string) {
    return this.service.updateStatus(id, status, {});
  }

}
