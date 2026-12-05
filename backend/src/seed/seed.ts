import { PrismaService } from '../database/prisma.service';
import * as bcrypt from 'bcryptjs';

const prisma = new PrismaService();

async function main() {
  await prisma.$connect();

  // Platform tenant
  let tenant = await prisma.tenants.upsert({
    where: { slug: 'platform' },
    update: {},
    create: {
      name: 'Trading Platform',
      slug: 'platform',
      status: 'ACTIVE',
    },
  });

  // Super admin user
  const superAdmin = await prisma.users.upsert({
    where: { email: 'admin@platform.local' },
    update: {},
    create: {
      email: 'admin@platform.local',
      passwordHash: await bcrypt.hash('Admin@123', 10),
      firstName: 'Super',
      lastName: 'Admin',
      tenantId: tenant.id,
      status: 'ACTIVE',
    },
  });

  // Roles
  const [superAdminRole, saasAdminRole, traderRole, viewerRole] = await Promise.all(
    ['super_admin', 'saas_admin', 'trader', 'viewer'].map((code) =>
      prisma.roles.upsert({
        where: { code },
        update: {},
        create: {
          tenantId: tenant.id,
          name: code.replace('_', ' ').toUpperCase(),
          code,
        },
      }),
    ),
  );

  await prisma.userRoles.upsert({
    where: { userId_roleId: { userId: superAdmin.id, roleId: superAdminRole.id } },
    update: { tenantId: tenant.id },
    create: { userId: superAdmin.id, roleId: superAdminRole.id, tenantId: tenant.id },
  });

  // Broker master
  await prisma.brokerMaster.createMany({
    skipDuplicates: true,
    data: [
      { code: 'ALICEBLUE', name: 'Alice Blue', displayName: 'Alice Blue', authType: 'oauth', isEnabled: true },
      { code: 'ANGELONE', name: 'Angel One', displayName: 'Angel One', authType: 'oauth', isEnabled: true },
    ],
  });

  console.log('Seed complete');
}

main()
  .catch((e) => { console.error(e); process.exit(1); })
  .finally(async () => { await prisma.$disconnect(); });