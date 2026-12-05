import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class ExecutionEngineService {
  private readonly logger = new Logger(ExecutionEngineService.name);

  constructor(private prisma: PrismaService) {}

  async distributeSignal(signalId: string) {
    const signal = await this.prisma.tradingSignals.findUnique({
      where: { id: signalId },
      include: { group: { include: { groupAccounts: { include: { brokerAccount: { include: { broker: true } } } } } } },
    });
    if (!signal) return;

    const execConfig = await this.prisma.groupExecutionConfigs.findUnique({ where: { groupId: signal.groupId } });
    const parallel = execConfig?.parallelExecution ?? true;
    const executeOnMaster = execConfig?.executeOnMaster ?? false;

    const eligible = signal.group.groupAccounts.filter(
      (ga) => ga.isEnabled && !ga.isKillSwitched && (executeOnMaster || !ga.isMaster),
    );

    const jobs = eligible.map((ga) => ({
      signalId,
      tenantId: signal.tenantId,
      groupId: signal.groupId,
      brokerAccountId: ga.brokerAccountId,
      isMaster: ga.isMaster,
      quantity: ga.fixedQuantity ?? (signal.quantity * ga.quantityMultiplier),
      idempotencyKey: `sig:${signalId}:acct:${ga.brokerAccountId}`,
      status: 'PENDING' as const,
    }));

    const created = await this.prisma.signalExecutionJobs.createMany({
      data: jobs,
      skipDuplicates: true,
    });

    // Route jobs to broker-specific execution streams
    try {
      const { Redis } = require('ioredis');
      const redis = new Redis(process.env.REDIS_URL ?? 'redis://localhost:6379');
      for (const job of jobs) {
        const acct = signal.group.groupAccounts.find((g) => g.brokerAccountId === job.brokerAccountId);
        const brokerCode = acct?.brokerAccount.broker.code.toLowerCase() ?? 'default';
        await redis.xadd(`execution:${brokerCode}`, '*', 'jobId', job.idempotencyKey, 'signalId', signalId, 'idempotencyKey', job.idempotencyKey);
      }
      redis.disconnect();
    } catch (e) {
      // Redis not available
    }

    this.logger.log(`Distributed signal ${signalId} to ${created.count} jobs`);
    return { signalId, jobsCreated: created.count, parallel };
  }
}