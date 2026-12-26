import { Controller, Get, Param, Patch, Post, Body, UseGuards, Query } from '@nestjs/common';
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
  @Permissions('executions:read')
  list(@CurrentUser() user: any, @Query('groupId') groupId?: string) {
    return this.service.findAll(user.tenantId, groupId);
  }

  @Get('orders')
  @Permissions('orders:read')
  orders(@CurrentUser() user: any) {
    return this.service.getOrders(user.tenantId);
  }

  @Get('live-activity')
  @Permissions('executions:read')
  liveActivity(@Query('groupId') groupId: string, @CurrentUser() user: any) {
    return this.service.getLiveGroupActivity(groupId, user.tenantId);
  }

  @Post('live-orders')
  @Permissions('trades:execute')
  placeLiveGroupOrder(@Body() body: any, @CurrentUser() user: any) {
    return this.service.placeLiveGroupOrder(body, user.tenantId, user.userId);
  }

  @Post('orders')
  @Permissions('trades:execute')
  placePaperOrder(@Body() body: any, @CurrentUser() user: any) {
    return this.service.placePaperOrder(body, user.tenantId, user.userId);
  }

  @Patch('orders/:id')
  @Permissions('trades:execute')
  modifyBrokerOrder(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.modifyBrokerOrder(id, body, user.tenantId);
  }

  @Post('orders/:id/cancel')
  @Permissions('trades:execute')
  cancelBrokerOrder(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.cancelBrokerOrder(id, user.tenantId);
  }

  @Patch('orders/broker/:brokerAccountId/:brokerOrderId')
  @Permissions('trades:execute')
  modifyLiveBrokerOrder(
    @Param('brokerAccountId') brokerAccountId: string,
    @Param('brokerOrderId') brokerOrderId: string,
    @Body() body: any,
    @CurrentUser() user: any,
  ) {
    return this.service.modifyLiveBrokerOrder(brokerAccountId, brokerOrderId, body, user.tenantId);
  }

  @Post('orders/broker/:brokerAccountId/:brokerOrderId/cancel')
  @Permissions('trades:execute')
  cancelLiveBrokerOrder(
    @Param('brokerAccountId') brokerAccountId: string,
    @Param('brokerOrderId') brokerOrderId: string,
    @CurrentUser() user: any,
  ) {
    return this.service.cancelLiveBrokerOrder(brokerAccountId, brokerOrderId, user.tenantId);
  }

  @Patch('orders/group/:groupId/:brokerAccountId/:brokerOrderId')
  @Permissions('trades:execute')
  modifyCommunityBrokerOrders(
    @Param('groupId') groupId: string,
    @Param('brokerAccountId') brokerAccountId: string,
    @Param('brokerOrderId') brokerOrderId: string,
    @Body() body: any,
    @CurrentUser() user: any,
  ) {
    return this.service.modifyCommunityBrokerOrders(groupId, brokerAccountId, brokerOrderId, body, user.tenantId);
  }

  @Post('orders/group/:groupId/:brokerAccountId/:brokerOrderId/cancel')
  @Permissions('trades:execute')
  cancelCommunityBrokerOrders(
    @Param('groupId') groupId: string,
    @Param('brokerAccountId') brokerAccountId: string,
    @Param('brokerOrderId') brokerOrderId: string,
    @CurrentUser() user: any,
  ) {
    return this.service.cancelCommunityBrokerOrders(groupId, brokerAccountId, brokerOrderId, user.tenantId);
  }

  @Get('positions')
  @Permissions('positions:read')
  positions(@CurrentUser() user: any) {
    return this.service.getPositions(user.tenantId);
  }


  @Post('positions/exit')
  @Permissions('trades:execute')
  exitPosition(@Body() body: any, @CurrentUser() user: any) {
    return this.service.exitBrokerPosition(body, user.tenantId, user.userId);
  }

  @Get('pnl')
  @Permissions('pnl:read')
  pnl(@CurrentUser() user: any) {
    return this.service.getPnl(user.tenantId);
  }

  @Get(':id')
  @Permissions('executions:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Patch(':id/status')
  @Permissions('trades:execute')
  status(@Param('id') id: string, @Query('status') status: string, @CurrentUser() user: any) {
    return this.service.updateStatus(id, status, user.tenantId);
  }
}
