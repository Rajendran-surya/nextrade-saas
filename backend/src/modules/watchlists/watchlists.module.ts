import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { WatchlistsService } from './watchlists.service';
import { WatchlistsController } from './watchlists.controller';

@Module({
  providers: [WatchlistsService, PrismaService],
  controllers: [WatchlistsController],
  exports: [WatchlistsService],
})
export class WatchlistsModule {}