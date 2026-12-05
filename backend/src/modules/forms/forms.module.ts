import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { FormsService } from './forms.service';
import { FormsController } from './forms.controller';

@Module({
  providers: [FormsService, PrismaService],
  controllers: [FormsController],
  exports: [FormsService],
})
export class FormsModule {}