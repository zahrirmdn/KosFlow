import { isNull } from 'drizzle-orm';
import { db, pool } from './index.js';
import { categories } from './schema.js';

interface DefaultCategorySeed {
  name: string;
  type: 'expense' | 'income';
  icon: string;
  colorHex: string;
}

const DEFAULT_CATEGORIES: DefaultCategorySeed[] = [
  // Expense categories
  { name: 'Makan & Minum', type: 'expense', icon: 'fork.knife', colorHex: '#F97316' },
  { name: 'Transportasi', type: 'expense', icon: 'car.fill', colorHex: '#3B82F6' },
  { name: 'Sewa & Utilitas Kos', type: 'expense', icon: 'house.fill', colorHex: '#14B8A6' },
  { name: 'Belanja', type: 'expense', icon: 'bag.fill', colorHex: '#EC4899' },
  { name: 'Hiburan', type: 'expense', icon: 'gamecontroller.fill', colorHex: '#8B5CF6' },
  { name: 'Lainnya', type: 'expense', icon: 'ellipsis.circle.fill', colorHex: '#64748B' },
  // Income categories
  { name: 'Gaji / Uang Saku', type: 'income', icon: 'banknote.fill', colorHex: '#22C55E' },
  { name: 'Bonus / Lainnya', type: 'income', icon: 'plus.circle.fill', colorHex: '#10B981' },
];

async function seedDefaultCategories() {
  const result = await db.transaction(async (tx) => {
    const existing = await tx
      .select({
        id: categories.id,
        name: categories.name,
        type: categories.type,
      })
      .from(categories)
      .where(isNull(categories.userId));

    const existingKeys = new Set(existing.map((c) => `${c.type}:${c.name}`));

    const toInsert = DEFAULT_CATEGORIES.filter(
      (cat) => !existingKeys.has(`${cat.type}:${cat.name}`)
    ).map((cat) => ({
      userId: null,
      name: cat.name,
      type: cat.type,
      icon: cat.icon,
      colorHex: cat.colorHex,
    }));

    if (toInsert.length > 0) {
      await tx.insert(categories).values(toInsert);
    }

    return {
      insertedCount: toInsert.length,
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
