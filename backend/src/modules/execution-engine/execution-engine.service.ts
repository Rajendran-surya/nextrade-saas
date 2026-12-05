import { Injectable, Logger, NotFoundException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class ExecutionEngineService {
  private readonly logger = new Logger(ExecutionEngineService.name);

  constructor(private prisma: PrismaService) {}

  async distributeSignal(signalId: string) {
    const signal = await this.prisma.tradingSignals.findUnique({
      where: { id: signalId },
      include: {
        group: {
          include: {
            groupAccounts: {
              include: { brokerAccount: { include: { broker: true } } },
            },
          },
        },
      },
    });
    if (!signal || !signal.group) throw new NotFoundException('Signal or trading group not found');
    if (!signal.groupId) throw new BadRequestException('Signal is not linked to a trading group');
    if (!signal.quantity || signal.quantity <= 0) {
      throw new BadRequestException('Signal quantity must be a positive whole number');
    }

    const execConfig = await this.prisma.groupExecutionConfigs.findUnique({
      where: { groupId: signal.groupId },
    });
    const parallel = execConfig?.parallelExecution ?? true;
    const executeOnMaster = execConfig?.executeOnMaster ?? false;

    const eligible = signal.group.groupAccounts.filter(
      (account) => account.isEnabled && !account.isKillSwitched &&
        (executeOnMaster || !account.isMaster),
    );
    if (eligible.length === 0) {
      return { signalId, jobsCreated: 0, parallel };
    }

    const jobs = eligible.map((account) => ({
      signalId,
      tenantId: signal.tenantId,
      groupId: signal.groupId!,
      brokerAccountId: account.brokerAccountId,
      isMaster: account.isMaster,
      quantity: account.fixedQuantity ??
        Math.max(1, Math.round(signal.quantity! * account.quantityMultiplier)),
      idempotencyKey: `sig:${signalId}:acct:${account.brokerAccountId}`,
      status: 'PENDING' as const,
    }));

    // Avoid duplicate jobs when a distribution request is retried.
    const keys = jobs.map((job) => job.idempotencyKey);
    const existing = await this.prisma.signalExecutionJobs.findMany({
      where: { signalId, idempotencyKey: { in: keys } },
      select: { idempotencyKey: true },
    });
    const existingKeys = new Set(existing.map((job) => job.idempotencyKey));
    const pending = jobs.filter((job) => !existingKeys.has(job.idempotencyKey));

    const created = pending.length
      ? await this.prisma.signalExecutionJobs.createMany({ data: pending })
      : { count: 0 };

    // Publish persisted job IDs. This queues work only; it does not submit live broker orders.
    try {
      const persistedJobs = await this.prisma.signalExecutionJobs.findMany({
        where: { signalId, idempotencyKey: { in: keys } },
        select: { id: true, idempotencyKey: true, brokerAccountId: true },
      });
      const redisModule = require('ioredis');
      const Redis = redisModule.default ?? redisModule;
      const redis = new Redis(process.env.REDIS_URL ?? 'redis://localhost:6379');
      try {
        for (const job of persistedJobs) {
          const account = signal.group.groupAccounts.find(
            (groupAccount) => groupAccount.brokerAccountId === job.brokerAccountId,
          );
          const brokerCode = account?.brokerAccount.broker.code.toLowerCase() ?? 'default';
          await redis.xadd(
            `execution:${brokerCode}`,
            '*',
            'jobId', job.id,
            'signalId', signalId,
            'idempotencyKey', job.idempotencyKey ?? '',
          );
        }
      } finally {
        redis.disconnect();
      }
    } catch (error) {
      this.logger.warn(`Signal ${signalId} jobs saved, but Redis queue publish failed: ${String(error)}`);
    }

    this.logger.log(`Distributed signal ${signalId} to ${created.count} new jobs`);
    return { signalId, jobsCreated: jobs.length, newJobsCreated: created.count, parallel };
  }
}
