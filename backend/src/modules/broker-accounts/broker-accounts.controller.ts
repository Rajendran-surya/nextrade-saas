import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards } from '@nestjs/common';
import { BrokerAccountsService } from './broker-accounts.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('broker-accounts')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class BrokerAccountsController {
  constructor(private service: BrokerAccountsService) {}

  @Get('brokers')
  @Permissions('broker-accounts:read')
  brokers(@CurrentUser() user: any) {
    return this.service.findBrokers(user.tenantId);
  }

  @Get()
  @Permissions('broker-accounts:read')
  list(@CurrentUser() user: any) {
    return this.service.findAll(user.tenantId);
  }

  @Get(':id')
  @Permissions('broker-accounts:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('broker-accounts:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('broker-accounts:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('broker-accounts:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }

  @Get(':id/credentials')
  @Permissions('broker-accounts:read')
  credentials(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.credentialsMetadata(id, user.tenantId);
  }

  @Post(':id/connect')
  @Permissions('broker-accounts:update')
  connect(@Param('id') id: string, @Body() body: { totp: string }, @CurrentUser() user: any) {
    return this.service.testConnection(id, user.tenantId, body?.totp);
  }
}
