import { Controller, Get, Post, Body, Param, Patch, UseGuards, Query } from '@nestjs/common';
import { SubscriptionsService } from './subscriptions.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('subscriptions')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class SubscriptionsController {
  constructor(private service: SubscriptionsService) {}

  @Get('plans')
  @Permissions('subscriptions:read')
  plans() {
    return this.service.findPlans();
  }

  @Get('plans/:id')
  @Permissions('subscriptions:read')
  plan(@Param('id') id: string) {
    return this.service.findPlan(id);
  }

  @Post('plans')
  @Permissions('subscriptions:update')
  createPlan(@Body() body: any) {
    return this.service.createPlan(body);
  }

  @Patch('plans/:id')
  @Permissions('subscriptions:update')
  updatePlan(@Param('id') id: string, @Body() body: any) {
    return this.service.updatePlan(id, body);
  }

  @Get('tenant')
  @Permissions('subscriptions:read')
  tenantSubscription(@CurrentUser() user: any) {
    return this.service.findTenantSubscription(user.tenantId);
  }

  @Post('tenant')
  @Permissions('subscriptions:update')
  assignPlan(@Body() body: { planId: string }, @CurrentUser() user: any) {
    return this.service.assignPlan(user.tenantId, body.planId);
  }
}