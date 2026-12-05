import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { PagesService } from './pages.service';
import { PagesController } from './pages.controller';

@Module({
  providers: [PagesService, PrismaService],
  controllers: [PagesController],
  exports: [PagesService],
})
export class PagesModule {}