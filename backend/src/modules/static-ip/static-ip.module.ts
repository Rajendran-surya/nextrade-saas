import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { StaticIpController } from './static-ip.controller';
import { StaticIpService } from './static-ip.service';

@Module({
  providers: [StaticIpService, PrismaService],
  controllers: [StaticIpController],
})
export class StaticIpModule {}
