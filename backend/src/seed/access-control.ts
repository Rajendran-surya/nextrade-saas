import { PrismaService } from '../database/prisma.service';

const definitions: Array<[string, string, string]> = [
  ...(['groups','broker-accounts','watchlists','users','roles','tenants','menus','modules','settings'] as const)
    .flatMap((module) => ['read','create','update','delete'].map((action) => [
      module + ':' + action, module.replace('-', ' '), module,
    ] as [string,string,string])),
  ['trades:execute','Trade execution','trades'],
  ['executions:read','Execution history','executions'],
  ['orders:read','Orders','orders'],
  ['positions:read','Positions','positions'],
  ['pnl:read','Profit and loss','pnl'],
  ['subscriptions:read','Subscriptions','subscriptions'],
  ['subscriptions:update','Subscriptions','subscriptions'],
  ['notifications:read','Notifications','notifications'],
  ['notifications:update','Notifications','notifications'],
  ['audit:read','Audit logs','audit'],
  ['instruments:read','Instrument master','instruments'],
  ['instruments:manage','Manage instrument master','instruments'],
];

const grants: Record<string, string[]> = {
  saas_admin: [
    'groups:read','groups:create','groups:update','groups:delete',
    'broker-accounts:read','broker-accounts:create','broker-accounts:update','broker-accounts:delete',
    'watchlists:read','watchlists:create','watchlists:update','watchlists:delete',
    'trades:execute','executions:read','orders:read','positions:read','pnl:read',
    'users:read','users:create','users:update','users:delete','roles:read','roles:create','roles:update',
    'tenants:read','tenants:update','menus:read','menus:create','menus:update','menus:delete',
    'modules:read','settings:read','settings:update','settings:delete',
    'subscriptions:read','subscriptions:update','notifications:read','notifications:update','audit:read','instruments:read','instruments:manage',
  ],
  trader: [
    'groups:read','broker-accounts:read','watchlists:read','watchlists:create','watchlists:update','watchlists:delete',
    'trades:execute','executions:read','orders:read','positions:read','pnl:read','notifications:read','notifications:update','instruments:read',
  ],
  viewer: [
    'groups:read','broker-accounts:read','watchlists:read','executions:read','orders:read','positions:read','pnl:read','notifications:read','notifications:update','instruments:read',
  ],
};

export async function seedAccessControl(prisma: PrismaService, tenantId: string) {
  const roles = await prisma.roles.findMany({ where: { code: { in: ['super_admin', 'saas_admin', 'trader', 'viewer'] } } });
  const roleByCode = new Map(roles.map((role) => [role.code, role]));
  const permissions = await Promise.all(definitions.map(([code, name, moduleCode]) =>
    prisma.permissions.upsert({
      where: { code },
      update: { name, moduleCode, tenantId: null },
      create: { code, name, moduleCode, tenantId: null },
    }),
  ));
  const permissionByCode = new Map(permissions.map((permission) => [permission.code, permission]));

  for (const [roleCode, codes] of Object.entries(grants)) {
    const role = roleByCode.get(roleCode);
    if (!role) continue;
    for (const code of codes) {
      const permission = permissionByCode.get(code);
      if (!permission) continue;
      await prisma.rolePermissions.upsert({
        where: { roleId_permissionId: { roleId: role.id, permissionId: permission.id } },
        update: {},
        create: { roleId: role.id, permissionId: permission.id },
      });
    }
  }

  await Promise.all([
    prisma.brokers.upsert({
      where: { code: 'ALICEBLUE' },
      update: { name: 'Alice Blue', displayName: 'Alice Blue', isEnabled: true },
      create: { code: 'ALICEBLUE', name: 'Alice Blue', displayName: 'Alice Blue', authType: 'oauth', isEnabled: true },
    }),
    prisma.brokers.upsert({
      where: { code: 'ANGELONE' },
      update: { name: 'Angel One', displayName: 'Angel One', isEnabled: true },
      create: { code: 'ANGELONE', name: 'Angel One', displayName: 'Angel One', authType: 'oauth', isEnabled: true },
    }),
  ]);
}
