import { and, eq, isNull } from 'drizzle-orm';
import { db, pool } from './index.js';
import { categories } from './schema.js';

type CategoryBucket = 'income' | 'expense' | 'bill' | 'debt' | 'savings';

interface DefaultCategorySeed {
  name: string;
  type: 'income' | 'expense';
  bucket: CategoryBucket;
  icon: string;
  colorHex: string;
}

const DEFAULT_CATEGORIES: DefaultCategorySeed[] = [
  // Expense bucket
  { name: 'Makan & Minum', type: 'expense', bucket: 'expense', icon: 'fork.knife', colorHex: '#F97316' },
  { name: 'Transportasi', type: 'expense', bucket: 'expense', icon: 'car.fill', colorHex: '#3B82F6' },
  { name: 'Belanja', type: 'expense', bucket: 'expense', icon: 'bag.fill', colorHex: '#EC4899' },
  { name: 'Hiburan', type: 'expense', bucket: 'expense', icon: 'gamecontroller.fill', colorHex: '#8B5CF6' },
  { name: 'Lainnya', type: 'expense', bucket: 'expense', icon: 'ellipsis.circle.fill', colorHex: '#64748B' },
  // Bill bucket
  { name: 'Sewa & Utilitas Kos', type: 'expense', bucket: 'bill', icon: 'house.fill', colorHex: '#0A84FF' },
  { name: 'Listrik & Air', type: 'expense', bucket: 'bill', icon: 'bolt.fill', colorHex: '#F59E0B' },
  { name: 'Internet & Wi-Fi', type: 'expense', bucket: 'bill', icon: 'wifi', colorHex: '#0A84FF' },
  // Debt bucket
  { name: 'Cicilan / PayLater', type: 'expense', bucket: 'debt', icon: 'creditcard.fill', colorHex: '#EF4444' },
  { name: 'Angsuran Pinjaman', type: 'expense', bucket: 'debt', icon: 'banknote', colorHex: '#F87171' },
  // Savings bucket
  { name: 'Tabungan Kos', type: 'expense', bucket: 'savings', icon: 'tray.full.fill', colorHex: '#10B981' },
  { name: 'Dana Darurat', type: 'expense', bucket: 'savings', icon: 'shield.lefthalf.filled', colorHex: '#34D399' },
  // Income bucket
  { name: 'Gaji / Uang Saku', type: 'income', bucket: 'income', icon: 'banknote.fill', colorHex: '#22C55E' },
  { name: 'Bonus / Lainnya', type: 'income', bucket: 'income', icon: 'plus.circle.fill', colorHex: '#10B981' },
];

async function seedDefaultCategories() {
  const result = await db.transaction(async (tx) => {
    const existing = await tx
      .select({
        id: categories.id,
        name: categories.name,
        type: categories.type,
        bucket: categories.bucket,
      })
      .from(categories)
      .where(isNull(categories.userId));

    const existingByKey = new Map(existing.map((c) => [`${c.type}:${c.name}`, c]));

    const toInsert = DEFAULT_CATEGORIES.filter(
      (cat) => !existingByKey.has(`${cat.type}:${cat.name}`)
    ).map((cat) => ({
      userId: null,
      name: cat.name,
      type: cat.type,
      bucket: cat.bucket,
      icon: cat.icon,
      colorHex: cat.colorHex,
    }));

    if (toInsert.length > 0) {
      await tx.insert(categories).values(toInsert);
    }

    let updatedCount = 0;
    for (const cat of DEFAULT_CATEGORIES) {
      const current = existingByKey.get(`${cat.type}:${cat.name}`);
      if (current && current.bucket !== cat.bucket) {
        await tx
          .update(categories)
          .set({ bucket: cat.bucket, icon: cat.icon, colorHex: cat.colorHex })
          .where(and(eq(categories.id, current.id), isNull(categories.userId)));
        updatedCount += 1;
      }
    }

    return {
      insertedCount: toInsert.length,
      updatedCount,
      existingCount: existing.length,
      totalSystemCategories: existing.length + toInsert.length,
    };
  });

  console.log('[seed] Default system categories sync complete:', result);
}

seedDefaultCategories()
  .catch((err) => {
    console.error('[seed] Failed to seed default categories:', err);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
