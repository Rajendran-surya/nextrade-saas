import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { MenusService } from './menus.service';
import { MenusController } from './menus.controller';

@Module({
  providers: [MenusService, PrismaService],
  controllers: [MenusController],
  exports: [MenusService],
})
export class MenusModule {}