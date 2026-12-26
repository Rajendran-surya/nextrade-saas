import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsService } from '../broker-accounts/broker-accounts.service';

type PaperOrderInput = {
  symbol: string;
  exchange?: string;
  side: string;
  quantity: number;
  price: number;
};

@Injectable()
export class ExecutionsService {
  constructor(private prisma: PrismaService, private brokerAccounts: BrokerAccountsService) {}

  findAll(tenantId: string, groupId?: string) {
    return this.prisma.signalExecutionJobs.findMany({
      where: { tenantId, ...(groupId ? { groupId } : {}) },
      include: { signal: true, brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  async findOne(id: string, tenantId: string) {
    const job = await this.prisma.signalExecutionJobs.findFirst({
      where: { id, tenantId },
      include: { signal: true, brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } }, executionLogs: true },
    });
    if (!job) throw new NotFoundException('Execution not found');
    return job;
  }

  async updateStatus(id: string, status: string, tenantId: string) {
    const job = await this.findOne(id, tenantId);
    const allowed = ['PENDING', 'PROCESSING', 'COMPLETED', 'FAILED', 'CANCELLED'];
    if (!allowed.includes(status)) throw new BadRequestException('Invalid execution status');
    return this.prisma.signalExecutionJobs.update({ where: { id: job.id }, data: { status } });
  }

  async addExecutionLog(signalId: string, executionJobId: string, tenantId: string, level: string, message: string, details: any) {
    return this.prisma.executionLogs.create({ data: { tenantId, signalId, executionJobId, level, message, details } });
  }



  async getLiveGroupActivity(groupId: string, tenantId: string) {
    const group: any = await this.prisma.tradingGroups.findFirst({
      where: { id: groupId, tenantId, deletedAt: null },
      include: {
        masterAccount: { include: { broker: true } },
        groupAccounts: { where: { isEnabled: true, isMaster: false }, include: { brokerAccount: { include: { broker: true } } } },
      },
    });
    if (!group) throw new NotFoundException('Trading group not found');

    // TradeStation community activity is the aggregate of enabled CHILD accounts only.
    // The master account is intentionally excluded: it is a separate control account,
    // not a child execution destination and must never leak into community child totals.
    const accounts = group.groupAccounts
      .filter((link: any) => link.isEnabled && !link.isMaster && link.brokerAccount)
      .map((link: any) => link.brokerAccount)
      .filter((account: any, index: number, all: any[]) =>
        all.findIndex((item: any) => item.id === account.id) === index,
      );
    const active = accounts.filter((account: any) =>
      account.authStatus === 'AUTHENTICATED' &&
      account.connectionStatus === 'CONNECTED' &&
      account.accountStatus === 'ACTIVE',
    );

    const results = await Promise.all(active.map(async (account: any) => {
      try {
        const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
        const responses = await Promise.allSettled([
          live.adapter.getOrders(live.session),
          live.adapter.getPositions(live.session),
          live.adapter.getHoldings(live.session),
          live.adapter.getTrades(live.session),
          live.adapter.getFunds(live.session),
        ]);
        const value = (index: number): any =>
          responses[index].status === 'fulfilled'
            ? (responses[index] as PromiseFulfilledResult<any>).value
            : [];
        const orders = value(0) as any[];
        const positions = value(1) as any[];
        const holdings = value(2) as any[];
        const trades = (value(3) as any[]).sort((a, b) =>
          new Date(a.tradedAt ?? 0).getTime() - new Date(b.tradedAt ?? 0).getTime(),
        );
        const funds = responses[4].status === 'fulfilled'
          ? (responses[4] as PromiseFulfilledResult<any>).value
          : null;
        const annotate = (rows: any[]) => rows.map((row) => ({
          ...row, accountId: account.id, accountName: account.accountName, brokerCode: account.broker.code,
        }));
        const apiErrors = responses.flatMap((response, index) => {
          if (response.status !== 'rejected') return [];
          const reason: any = (response as PromiseRejectedResult).reason;
          const safeResponse = typeof reason?.getResponse === 'function' ? reason.getResponse() : reason?.response?.data ?? null;
          const httpStatus = typeof reason?.getStatus === 'function' ? reason.getStatus() : reason?.response?.status ?? reason?.status ?? null;
          const errorCode = safeResponse && typeof safeResponse === 'object'
            ? safeResponse.errorCode ?? safeResponse.errorcode ?? safeResponse.code ?? null
            : null;
          return [{
            api: ['orders', 'positions', 'holdings', 'trades', 'funds'][index],
            message: String(safeResponse?.message ?? reason?.message ?? 'Broker API failed'),
            httpStatus,
            errorCode,
            brokerResponse: safeResponse,
          }];
        });

        // Realized P&L is calculated from executed broker trades, not submitted orders.
        const books = new Map<string, { quantity: number; averagePrice: number }>();
        let realizedPnl = 0;
        for (const trade of trades) {
          const key = `${trade.exchange}:${trade.symbol}`;
          const book = books.get(key) ?? { quantity: 0, averagePrice: 0 };
          const qty = Number(trade.quantity ?? 0);
          const price = Number(trade.price ?? 0);
          if (!Number.isFinite(qty) || qty <= 0 || !Number.isFinite(price)) continue;
          if (String(trade.transactionType).toUpperCase() === 'BUY') {
            const total = book.quantity * book.averagePrice + qty * price;
            book.quantity += qty;
            book.averagePrice = book.quantity > 0 ? total / book.quantity : 0;
          } else if (String(trade.transactionType).toUpperCase() === 'SELL') {
            const closed = Math.min(qty, book.quantity);
            realizedPnl += (price - book.averagePrice) * closed;
            book.quantity -= closed;
            if (book.quantity === 0) book.averagePrice = 0;
          }
          books.set(key, book);
        }
        return {
          accountId: account.id, accountName: account.accountName, brokerCode: account.broker.code,
          accountRole: account.id === group.masterAccountId ? 'MASTER' : 'CHILD',
          connected: true, orders: annotate(orders), positions: annotate(positions),
          holdings: annotate(holdings), trades: annotate(trades), funds, realizedPnl, apiErrors,
        };
      } catch (error: any) {
        return {
          accountId: account.id, accountName: account.accountName, brokerCode: account.broker.code,
          accountRole: account.id === group.masterAccountId ? 'MASTER' : 'CHILD',
          connected: false, error: error?.message ?? 'Broker request failed',
          orders: [], positions: [], holdings: [], trades: [], funds: null, realizedPnl: 0, apiErrors: [],
        };
      }
    }));

    return {
      groupId, mode: 'LIVE', accounts: results,
      disconnectedAccounts: accounts
        .filter((account: any) => !active.some((item: any) => item.id === account.id))
        .map((account: any) => ({
          id: account.id, accountName: account.accountName,
          accountRole: account.id === group.masterAccountId ? 'MASTER' : 'CHILD',
          status: account.connectionStatus, authStatus: account.authStatus,
        })),
      orders: results.flatMap((r: any) => r.orders),
      positions: results.flatMap((r: any) => r.positions),
      holdings: results.flatMap((r: any) => r.holdings),
      trades: results.flatMap((r: any) => r.trades),
      funds: results.filter((r: any) => r.funds).map((r: any) => ({
        accountId: r.accountId, accountName: r.accountName, ...r.funds,
      })),
      realizedPnl: results.reduce((sum: number, r: any) => sum + Number(r.realizedPnl ?? 0), 0),
      apiErrors: results.flatMap((r: any) => r.apiErrors.map((e: any) => ({
        accountName: r.accountName, accountId: r.accountId, ...e,
      }))),
    };
  }

  async placeLiveGroupOrder(input: any, tenantId: string, userId: string) {
    if (input.confirmLive !== true) throw new BadRequestException('Explicit live-order confirmation is required');
    const groupId = String(input.groupId ?? '');
    const symbol = String(input.symbol ?? '').trim().toUpperCase();
    const exchange = String(input.exchange ?? 'NSE').trim().toUpperCase();
    const side = String(input.side ?? '').trim().toUpperCase();
    const quantity = Number(input.quantity);
    const orderType = String(input.orderType ?? 'MARKET').toUpperCase();
    const productType = String(input.productType ?? 'INTRADAY').toUpperCase();
    const price = Number(input.price ?? 0);
    const idempotencyKey = String(input.idempotencyKey ?? '').trim();
    if (!groupId || !symbol || !idempotencyKey) throw new BadRequestException('Group, symbol and idempotency key are required');
    if (!['BUY', 'SELL'].includes(side)) throw new BadRequestException('Side must be BUY or SELL');
    if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Quantity must be a positive whole number');
    if (!['MARKET', 'LIMIT', 'STOPLOSS_LIMIT', 'STOPLOSS_MARKET'].includes(orderType)) throw new BadRequestException('Unsupported order type');
    if (!['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].includes(productType)) throw new BadRequestException('Unsupported product type');
    if (orderType !== 'MARKET' && (!Number.isFinite(price) || price <= 0)) throw new BadRequestException('A positive price is required for limit and stop-loss orders');

    const instrument = await this.prisma.instruments.findFirst({
      where: { isActive: true, exchange, OR: [{ symbol: { equals: symbol, mode: 'insensitive' } }, { tradingSymbol: { equals: symbol, mode: 'insensitive' } }] },
    });
    if (!instrument?.instrumentToken) throw new NotFoundException('Instrument/token not found. Import the latest Angel One scrip master first.');

    const group: any = await this.prisma.tradingGroups.findFirst({
      where: { id: groupId, tenantId, deletedAt: null, status: 'ACTIVE', isKillSwitched: false },
      include: { groupAccounts: { where: { isEnabled: true, isKillSwitched: false, isMaster: false }, include: { brokerAccount: { include: { broker: true } } } } },
    });
    if (!group) throw new NotFoundException('Active trading group not found or kill switch is enabled');
    const eligibleAccounts = input.brokerAccountId
      ? group.groupAccounts.filter((link: any) => link.brokerAccountId === String(input.brokerAccountId))
      : group.groupAccounts;
    if (input.brokerAccountId && eligibleAccounts.length === 0) {
      throw new BadRequestException('Selected broker account is not an enabled child account in this trading group');
    }
    if (!eligibleAccounts.length) throw new BadRequestException('This trading group has no enabled child broker accounts');

    const results: any[] = [];
    for (const link of eligibleAccounts) {
      const account = link.brokerAccount;
      const accountQuantity = link.fixedQuantity ?? Math.floor(quantity * Number(link.quantityMultiplier ?? 1));
      if (accountQuantity <= 0) {
        results.push({ accountId: account.id, accountName: account.accountName, status: 'SKIPPED', message: 'Calculated account quantity is zero' });
        continue;
      }
      const key = `${idempotencyKey}:${account.id}`;
      const existing = await this.prisma.signalExecutionJobs.findFirst({ where: { tenantId, idempotencyKey: key } });
      if (existing) {
        results.push({ accountId: account.id, accountName: account.accountName, executionId: existing.id, status: existing.status, message: 'Duplicate request ignored' });
        continue;
      }
      const job = await this.prisma.signalExecutionJobs.create({
        data: { tenantId, groupId, brokerAccountId: account.id, quantity: accountQuantity, idempotencyKey: key, status: 'PROCESSING', payload: { symbol, exchange, side, orderType, productType, requestedQuantity: quantity } },
      });
      try {
        if (account.broker.code !== 'ANGELONE') throw new BadRequestException(`Live adapter not enabled for ${account.broker.code}`);
        if (account.accountStatus !== 'ACTIVE' || account.authStatus !== 'AUTHENTICATED' || account.connectionStatus !== 'CONNECTED') throw new BadRequestException('Broker account is not active and authenticated');
        const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
        if (link.riskLimitPerOrder && Number(link.riskLimitPerOrder) > 0) {
          let estimatedPrice = price;
          if (orderType === 'MARKET') {
            const quoteRows = await live.adapter.getQuotes(live.session, [`${exchange}|${instrument.tradingSymbol ?? instrument.symbol}|${instrument.instrumentToken}`]);
            estimatedPrice = Number(quoteRows[0]?.ltp ?? 0);
          }
          if (estimatedPrice <= 0) throw new BadRequestException('Cannot verify per-order risk without a valid price');
          if (estimatedPrice * accountQuantity > Number(link.riskLimitPerOrder)) throw new BadRequestException('Per-order risk limit exceeded for this child account');
        }
        if (side === 'SELL') {
          const positions = await live.adapter.getPositions(live.session);
          const position = positions.find((p) => p.symbol === (instrument.tradingSymbol ?? instrument.symbol) && p.exchange === exchange);
          if (!position || position.quantity < accountQuantity) throw new BadRequestException('Insufficient live broker position to sell this quantity');
        }
        const ack = await live.adapter.placeOrder(live.session, {
          symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, transactionType: side,
          orderType, productType, quantity: accountQuantity, price: orderType === 'MARKET' ? 0 : price,
          validity: 'DAY', clientOrderId: key.slice(0, 19),
          symbolToken: instrument.instrumentToken,
        } as any);
        await this.prisma.$transaction([
          this.prisma.orders.create({ data: {
            tenantId, userId, brokerAccountId: account.id, jobId: job.id,
            symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, side, quantity: accountQuantity,
            price: orderType === 'MARKET' ? null : price, status: ack.status,
            brokerOrderId: ack.brokerOrderId || null, clientOrderId: key.slice(0, 19),
          } }),
          this.prisma.signalExecutionJobs.update({ where: { id: job.id }, data: { status: ack.status, payload: { symbol, exchange, side, orderType, productType, brokerOrderId: ack.brokerOrderId ?? null, brokerStatus: ack.status, brokerResponse: ack.raw ?? null, message: ack.message } } }),
        ]);
        results.push({ accountId: account.id, accountName: account.accountName, executionId: job.id, brokerOrderId: ack.brokerOrderId, status: ack.status, brokerConfirmed: ack.status === 'BROKER_CONFIRMED', message: ack.message ?? 'Broker response received; verify the broker order book.', brokerResponse: ack.raw ?? null });
      } catch (error: any) {
        const brokerError = typeof error?.getResponse === 'function' ? error.getResponse() : null;
        const errorMessage = typeof brokerError === 'string'
          ? brokerError
          : brokerError?.message ?? error?.message ?? 'Broker request failed';
        const errorCode = brokerError?.errorCode ?? brokerError?.httpStatus ?? error?.status ?? null;
        const brokerResponse = brokerError?.brokerResponse ?? brokerError ?? error?.response?.data ?? null;
        await this.prisma.signalExecutionJobs.update({
          where: { id: job.id },
          data: { status: 'FAILED', payload: { symbol, exchange, side, error: errorMessage, errorCode, brokerResponse } },
        });
        results.push({
          accountId: account.id, accountName: account.accountName, executionId: job.id,
          status: 'FAILED', message: errorMessage, errorCode, brokerResponse,
        });
      }
    }
    return { groupId, symbol, exchange, side, results, submitted: results.filter((r) => r.status === 'BROKER_CONFIRMED').length, failed: results.filter((r) => r.status === 'FAILED').length };
  }

  async modifyBrokerOrder(orderId: string, changes: any, tenantId: string) {
    const order: any = await this.prisma.orders.findFirst({
      where: { id: orderId, tenantId },
      include: { brokerAccount: { include: { broker: true } } },
    });
    if (!order) throw new NotFoundException('Order not found');
    if (!order.brokerAccountId || !order.brokerOrderId || !order.brokerAccount) {
      throw new BadRequestException('This is not a broker-submitted order and cannot be modified through the broker API');
    }
    if (order.brokerAccount.broker.code !== 'ANGELONE') {
      throw new BadRequestException(`Order modification is not enabled for ${order.brokerAccount.broker.code}`);
    }
    const allowed: any = {};
    if (changes.quantity !== undefined) {
      const quantity = Number(changes.quantity);
      if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Quantity must be a positive whole number');
      allowed.quantity = quantity;
    }
    if (changes.price !== undefined) {
      const price = Number(changes.price);
      if (!Number.isFinite(price) || price <= 0) throw new BadRequestException('Price must be positive');
      allowed.price = price;
    }
    if (changes.triggerPrice !== undefined) {
      const triggerPrice = Number(changes.triggerPrice);
      if (!Number.isFinite(triggerPrice) || triggerPrice < 0) throw new BadRequestException('Trigger price must be zero or positive');
      allowed.triggerPrice = triggerPrice;
    }
    if (changes.orderType !== undefined) {
      if (!['LIMIT', 'MARKET', 'STOPLOSS_LIMIT', 'STOPLOSS_MARKET'].includes(String(changes.orderType).toUpperCase())) throw new BadRequestException('Unsupported order type');
      allowed.orderType = String(changes.orderType).toUpperCase();
    }
    if (Object.keys(allowed).length === 0) throw new BadRequestException('Provide at least one supported order change');
    const live = await this.brokerAccounts.getLiveSession(order.brokerAccountId, tenantId);
    const current = (await live.adapter.getOrders(live.session)).find((item) => item.brokerOrderId === order.brokerOrderId);
    if (!current) throw new BadRequestException('Order is not present in the current broker order book');
    if (!['OPEN', 'PENDING', 'PARTIAL', 'TRIGGER PENDING'].includes(String(current.status).toUpperCase())) {
      throw new BadRequestException(`Broker order status ${current.brokerStatus ?? current.status} is not modifiable`);
    }
    const ack = await live.adapter.modifyOrder(live.session, order.brokerOrderId, allowed);
    const savedOrder = await this.prisma.orders.update({
      where: { id: order.id },
      data: { quantity: allowed.quantity ?? order.quantity, price: allowed.price ?? order.price, status: ack.status },
      include: { brokerAccount: { select: { id: true, accountName: true, broker: { select: { code: true, name: true } } } } },
    });
    return { order: savedOrder, brokerOrderId: ack.brokerOrderId ?? order.brokerOrderId, status: ack.status,
      message: ack.message ?? 'Modify response received from broker.', brokerResponse: ack.raw ?? null,
      brokerConfirmed: true, orderBookVerified: false };
  }

  async cancelBrokerOrder(orderId: string, tenantId: string) {
    const order: any = await this.prisma.orders.findFirst({
      where: { id: orderId, tenantId },
      include: { brokerAccount: { include: { broker: true } } },
    });
    if (!order) throw new NotFoundException('Order not found');
    if (!order.brokerAccountId || !order.brokerOrderId || !order.brokerAccount) {
      throw new BadRequestException('This is not a broker-submitted order and cannot be cancelled through the broker API');
    }
    if (order.brokerAccount.broker.code !== 'ANGELONE') {
      throw new BadRequestException(`Order cancellation is not enabled for ${order.brokerAccount.broker.code}`);
    }
    const live = await this.brokerAccounts.getLiveSession(order.brokerAccountId, tenantId);
    const current = (await live.adapter.getOrders(live.session)).find((item) => item.brokerOrderId === order.brokerOrderId);
    if (!current) throw new BadRequestException('Order is not present in the current broker order book');
    if (!['OPEN', 'PENDING', 'PARTIAL', 'TRIGGER PENDING'].includes(String(current.status).toUpperCase())) {
      throw new BadRequestException(`Broker order status ${current.brokerStatus ?? current.status} is not cancellable`);
    }
    const ack = await live.adapter.cancelOrder(live.session, order.brokerOrderId);
    const savedOrder = await this.prisma.orders.update({
      where: { id: order.id },
      data: { status: ack.status },
      include: { brokerAccount: { select: { id: true, accountName: true, broker: { select: { code: true, name: true } } } } },
    });
    return { order: savedOrder, brokerOrderId: ack.brokerOrderId ?? order.brokerOrderId, status: ack.status,
      message: ack.message ?? 'Cancel response received from broker.', brokerResponse: ack.raw ?? null,
      brokerConfirmed: true, orderBookVerified: false };
  }


  async modifyLiveBrokerOrder(brokerAccountId: string, brokerOrderId: string, changes: any, tenantId: string) {
    const account: any = await this.prisma.brokerAccounts.findFirst({
      where: { id: brokerAccountId, tenantId, deletedAt: null },
      include: { broker: true },
    });
    if (!account) throw new NotFoundException('Broker account not found in this tenant');
    if (account.broker.code !== 'ANGELONE') throw new BadRequestException('Live order modification is currently enabled for Angel One only');
    const allowed: any = {};
    if (changes.quantity !== undefined) {
      const quantity = Number(changes.quantity);
      if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Quantity must be a positive whole number');
      allowed.quantity = quantity;
    }
    if (changes.price !== undefined) {
      const price = Number(changes.price);
      if (!Number.isFinite(price) || price < 0) throw new BadRequestException('Price must be zero or positive');
      allowed.price = price;
    }
    if (changes.triggerPrice !== undefined) {
      const triggerPrice = Number(changes.triggerPrice);
      if (!Number.isFinite(triggerPrice) || triggerPrice < 0) throw new BadRequestException('Trigger price must be zero or positive');
      allowed.triggerPrice = triggerPrice;
    }
    if (changes.orderType !== undefined) {
      const orderType = String(changes.orderType).toUpperCase();
      if (!['LIMIT', 'MARKET', 'STOPLOSS_LIMIT', 'STOPLOSS_MARKET'].includes(orderType)) throw new BadRequestException('Unsupported order type');
      allowed.orderType = orderType;
    }
    if (changes.productType !== undefined) {
      const productType = String(changes.productType).toUpperCase();
      if (!['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].includes(productType)) throw new BadRequestException('Unsupported product type');
      allowed.productType = productType;
    }
    if (changes.validity !== undefined) {
      const validity = String(changes.validity).toUpperCase();
      if (!['DAY', 'IOC'].includes(validity)) throw new BadRequestException('Unsupported order validity');
      allowed.validity = validity;
    }
    if (!Object.keys(allowed).length) throw new BadRequestException('Provide at least one supported order change');
    const live = await this.brokerAccounts.getLiveSession(brokerAccountId, tenantId);
    const current = (await live.adapter.getOrders(live.session)).find((item) => item.brokerOrderId === brokerOrderId);
    if (!current) throw new BadRequestException('Order is not present in the selected account broker Order Book');
    if (!['OPEN', 'PENDING', 'PARTIAL', 'TRIGGER PENDING'].includes(String(current.status).toUpperCase())) {
      throw new BadRequestException(`Broker order status ${current.brokerStatus ?? current.status} is not modifiable`);
    }
    // Pass the exact raw order returned by this account's live Angel One Order Book.
    // The adapter must not fetch a second copy before sending modifyOrder.
    allowed.currentBrokerOrder = current.raw ?? {};
    const ack = await live.adapter.modifyOrder(live.session, brokerOrderId, allowed);
    const saved = await this.prisma.orders.findFirst({ where: { tenantId, brokerAccountId, brokerOrderId } });
    if (saved) await this.prisma.orders.update({ where: { id: saved.id }, data: {
      quantity: allowed.quantity ?? saved.quantity,
      price: allowed.price ?? saved.price,
      status: ack.status,
    } });
    return { brokerAccountId, brokerOrderId, status: ack.status, message: ack.message,
      brokerResponse: ack.raw ?? null, brokerConfirmed: false, orderBookVerified: false };
  }

  async cancelLiveBrokerOrder(brokerAccountId: string, brokerOrderId: string, tenantId: string) {
    const account: any = await this.prisma.brokerAccounts.findFirst({
      where: { id: brokerAccountId, tenantId, deletedAt: null },
      include: { broker: true },
    });
    if (!account) throw new NotFoundException('Broker account not found in this tenant');
    if (account.broker.code !== 'ANGELONE') throw new BadRequestException('Live order cancellation is currently enabled for Angel One only');
    const live = await this.brokerAccounts.getLiveSession(brokerAccountId, tenantId);
    const current = (await live.adapter.getOrders(live.session)).find((item) => item.brokerOrderId === brokerOrderId);
    if (!current) throw new BadRequestException('Order is not present in the selected account broker Order Book');
    if (!['OPEN', 'PENDING', 'PARTIAL', 'TRIGGER PENDING'].includes(String(current.status).toUpperCase())) {
      throw new BadRequestException(`Broker order status ${current.brokerStatus ?? current.status} is not cancellable`);
    }
    const ack = await live.adapter.cancelOrder(live.session, brokerOrderId);
    const saved = await this.prisma.orders.findFirst({ where: { tenantId, brokerAccountId, brokerOrderId } });
    if (saved) await this.prisma.orders.update({ where: { id: saved.id }, data: { status: ack.status } });
    return { brokerAccountId, brokerOrderId, status: ack.status, message: ack.message,
      brokerResponse: ack.raw ?? null, brokerConfirmed: false, orderBookVerified: false };
  }

  private async getCommunityOrderBatch(groupId: string, brokerAccountId: string, brokerOrderId: string, tenantId: string) {
    const group: any = await this.prisma.tradingGroups.findFirst({
      where: { id: groupId, tenantId, deletedAt: null },
      include: { groupAccounts: { where: { isEnabled: true, isMaster: false } } },
    });
    if (!group) throw new NotFoundException('Trade community not found');
    const anchor: any = await this.prisma.orders.findFirst({
      where: { tenantId, brokerAccountId, brokerOrderId },
      include: { job: true, brokerAccount: { include: { broker: true } } },
    });
    const childIds = group.groupAccounts.map((link: any) => link.brokerAccountId);
    const anchorKey = String(anchor?.job?.idempotencyKey ?? '');
    const accountSuffix = `:${brokerAccountId}`;
    if (!anchor?.job || anchor.job.groupId !== groupId || anchor.job.brokerAccountId !== brokerAccountId ||
        !childIds.includes(brokerAccountId) || !anchorKey.endsWith(accountSuffix)) {
      throw new BadRequestException('This order is not part of a child-account community execution batch');
    }
    // placeLiveGroupOrder creates one execution job per child using the same
    // request key plus the account ID. This exact key links sibling orders
    // without guessing by symbol, price, quantity or timestamp.
    const batchPrefix = anchorKey.slice(0, -accountSuffix.length);
    const jobs = await this.prisma.signalExecutionJobs.findMany({
      where: { tenantId, groupId, idempotencyKey: { startsWith: `${batchPrefix}:` }, isMaster: false, brokerAccountId: { in: childIds } },
      select: { id: true },
    });
    const jobIds = jobs.map((job: any) => job.id);
    if (!jobIds.length) throw new BadRequestException('No child-account executions were found for this community order');
    const orders: any[] = await this.prisma.orders.findMany({
      where: { tenantId, jobId: { in: jobIds }, brokerAccountId: { in: childIds }, brokerOrderId: { not: null } },
      include: { brokerAccount: { include: { broker: true } } },
      orderBy: { createdAt: 'asc' },
    });
    if (!orders.some((order) => order.brokerAccountId === brokerAccountId && order.brokerOrderId === brokerOrderId)) {
      throw new BadRequestException('Selected order is not included in the verified community execution batch');
    }
    return orders;
  }

  async modifyCommunityBrokerOrders(groupId: string, brokerAccountId: string, brokerOrderId: string, changes: any, tenantId: string) {
    const targets = await this.getCommunityOrderBatch(groupId, brokerAccountId, brokerOrderId, tenantId);
    const results = await Promise.all(targets.map(async (order) => {
      try {
        const result = await this.modifyLiveBrokerOrder(order.brokerAccountId, order.brokerOrderId, changes, tenantId);
        return { accountId: order.brokerAccountId, accountName: order.brokerAccount?.accountName, brokerOrderId: order.brokerOrderId, success: true, ...result };
      } catch (error: any) {
        return { accountId: order.brokerAccountId, accountName: order.brokerAccount?.accountName, brokerOrderId: order.brokerOrderId, success: false, message: error?.message ?? 'Broker modify failed' };
      }
    }));
    return { groupId, action: 'MODIFY', total: results.length, succeeded: results.filter((r) => r.success).length, failed: results.filter((r) => !r.success).length, results };
  }

  async cancelCommunityBrokerOrders(groupId: string, brokerAccountId: string, brokerOrderId: string, tenantId: string) {
    const targets = await this.getCommunityOrderBatch(groupId, brokerAccountId, brokerOrderId, tenantId);
    const results = await Promise.all(targets.map(async (order) => {
      try {
        const result = await this.cancelLiveBrokerOrder(order.brokerAccountId, order.brokerOrderId, tenantId);
        return { accountId: order.brokerAccountId, accountName: order.brokerAccount?.accountName, brokerOrderId: order.brokerOrderId, success: true, ...result };
      } catch (error: any) {
        return { accountId: order.brokerAccountId, accountName: order.brokerAccount?.accountName, brokerOrderId: order.brokerOrderId, success: false, message: error?.message ?? 'Broker cancel failed' };
      }
    }));
    return { groupId, action: 'CANCEL', total: results.length, succeeded: results.filter((r) => r.success).length, failed: results.filter((r) => !r.success).length, results };
  }

  async exitBrokerPosition(input: any, tenantId: string, userId: string) {
    const brokerAccountId = String(input.brokerAccountId ?? '');
    const symbol = String(input.symbol ?? '').trim().toUpperCase();
    const exchange = String(input.exchange ?? 'NSE').trim().toUpperCase();
    if (!brokerAccountId || !symbol) throw new BadRequestException('Broker account and symbol are required');
    const account: any = await this.prisma.brokerAccounts.findFirst({
      where: { id: brokerAccountId, tenantId, accountStatus: 'ACTIVE', authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED' },
      include: { broker: true },
    });
    if (!account) throw new BadRequestException('Broker account is not connected');
    if (account.broker.code !== 'ANGELONE') throw new BadRequestException(`Position exit is not enabled for ${account.broker.code}`);
    const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
    const position = (await live.adapter.getPositions(live.session)).find((item) =>
      String(item.symbol).toUpperCase() === symbol && String(item.exchange).toUpperCase() === exchange,
    );
    const netQuantity = Number(position?.quantity ?? 0);
    if (!position || !Number.isInteger(netQuantity) || netQuantity === 0) {
      throw new BadRequestException('No open net position was found at the broker');
    }
    const instrument = await this.prisma.instruments.findFirst({
      where: { isActive: true, exchange, OR: [{ symbol: { equals: symbol, mode: 'insensitive' } }, { tradingSymbol: { equals: symbol, mode: 'insensitive' } }] },
    });
    if (!instrument?.instrumentToken) throw new NotFoundException('Instrument token not found for this position');
    const quantity = Math.abs(netQuantity);
    const side = netQuantity > 0 ? 'SELL' : 'BUY';
    const productType = String(position.productType ?? 'INTRADAY').toUpperCase();
    const ack = await live.adapter.placeOrder(live.session, {
      symbol: instrument.tradingSymbol ?? instrument.symbol,
      exchange, transactionType: side, orderType: 'MARKET',
      productType: ['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].includes(productType) ? productType : 'INTRADAY',
      quantity, price: 0, validity: 'DAY', symbolToken: instrument.instrumentToken,
    } as any);
    const saved = await this.prisma.orders.create({
      data: {
        tenantId, userId, brokerAccountId: account.id,
        symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, side, quantity,
        status: ack.status, brokerOrderId: ack.brokerOrderId || null,
      },
    });
    return { order: saved, brokerOrderId: ack.brokerOrderId ?? null, status: ack.status, message: ack.message ?? 'Broker response received; verify the broker order book.', brokerResponse: ack.raw ?? null };
  }

  async placePaperOrder(input: PaperOrderInput, tenantId: string, userId: string) {
    const symbol = String(input.symbol ?? '').trim().toUpperCase();
    const side = String(input.side ?? '').trim().toUpperCase();
    const quantity = Number(input.quantity);
    const price = Number(input.price);
    if (!symbol) throw new BadRequestException('Symbol is required');
    if (!['BUY', 'SELL'].includes(side)) throw new BadRequestException('Side must be BUY or SELL');
    if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Quantity must be a positive whole number');
    if (!Number.isFinite(price) || price <= 0) throw new BadRequestException('A positive paper execution price is required');

    if (side === 'SELL') {
      const current = await this.calculatePositions(tenantId);
      const position = current.find((item) => item.symbol === symbol && item.exchange === (input.exchange || 'NSE'));
      if (!position || position.quantity < quantity) {
        throw new BadRequestException('Insufficient paper position to sell');
      }
    }

    return this.prisma.orders.create({
      data: {
        tenantId,
        userId,
        symbol,
        exchange: input.exchange || 'NSE',
        side,
        quantity,
        price,
        status: 'PAPER_FILLED',
      },
    });
  }

  async getOrders(tenantId: string) {
    const stored = await this.prisma.orders.findMany({
      where: { tenantId },
      include: { brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
    const accountIds = Array.from(new Set(stored.filter((order) => order.brokerAccountId && order.brokerOrderId).map((order) => order.brokerAccountId!)));
    const brokerOrders = new Map<string, Map<string, any>>();
    await Promise.all(accountIds.map(async (accountId) => {
      try {
        const live = await this.brokerAccounts.getLiveSession(accountId, tenantId);
        const rows = await live.adapter.getOrders(live.session);
        brokerOrders.set(accountId, new Map(rows.map((row) => [row.brokerOrderId, row])));
      } catch (_) {
        // Preserve the last saved broker acknowledgement when a session is offline.
      }
    }));
    return stored.map((order) => {
      const live = order.brokerAccountId && order.brokerOrderId
        ? brokerOrders.get(order.brokerAccountId)?.get(order.brokerOrderId)
        : null;
      return live ? {
        ...order,
        status: live.status,
        brokerStatus: live.brokerStatus,
        filledQuantity: live.filledQuantity,
        averagePrice: live.averagePrice,
        brokerUpdatedAt: live.placedAt,
      } : order;
    });
  }

  private async calculatePositions(tenantId: string) {
    const orders = await this.prisma.orders.findMany({
      where: { tenantId, status: 'PAPER_FILLED' },
      orderBy: { createdAt: 'asc' },
    });
    const positions = new Map<string, { symbol: string; exchange: string; quantity: number; averagePrice: number; realizedPnl: number }>();
    for (const order of orders) {
      const exchange = order.exchange || 'NSE';
      const key = exchange + ':' + order.symbol;
      const current = positions.get(key) ?? { symbol: order.symbol, exchange, quantity: 0, averagePrice: 0, realizedPnl: 0 };
      const price = Number(order.price ?? 0);
      if (order.side.toUpperCase() === 'BUY') {
        const totalCost = current.averagePrice * current.quantity + price * order.quantity;
        current.quantity += order.quantity;
        current.averagePrice = current.quantity > 0 ? totalCost / current.quantity : 0;
      } else if (order.side.toUpperCase() === 'SELL') {
        const sold = Math.min(order.quantity, current.quantity);
        current.realizedPnl += (price - current.averagePrice) * sold;
        current.quantity -= sold;
        if (current.quantity === 0) current.averagePrice = 0;
      }
      positions.set(key, current);
    }
    return Array.from(positions.values());
  }

  async getPositions(tenantId: string) {
    return (await this.calculatePositions(tenantId)).filter((position) => position.quantity > 0);
  }

  async getPnl(tenantId: string) {
    const positions = await this.calculatePositions(tenantId);
    return {
      realizedPnl: positions.reduce((sum, position) => sum + position.realizedPnl, 0),
      openPositions: positions.filter((position) => position.quantity > 0).map((position) => ({
        symbol: position.symbol,
        exchange: position.exchange,
        quantity: position.quantity,
        averagePrice: Number(position.averagePrice.toFixed(4)),
      })),
      mode: 'PAPER',
    };
  }
}
