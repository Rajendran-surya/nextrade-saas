import { PrismaService } from '../database/prisma.service';
import { seedAccessControl } from './access-control';

const prisma = new PrismaService();

async function main() {
  await prisma.$connect();
  const tenant = await prisma.tenants.findUnique({ where: { slug: 'platform' } });
  if (!tenant) throw new Error('Platform tenant is missing. Run the main seed first.');
  await seedAccessControl(prisma, tenant.id);
  console.log('Access-control seed complete');
}

main()
  .catch((error) => { console.error(error); process.exit(1); })
  .finally(async () => { await prisma.$disconnect(); });
