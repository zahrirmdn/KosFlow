import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  CreateWalletSchema,
  UpdateWalletSchema,
  WalletListQuerySchema,
  normalizeOptionalCardNumber,
  normalizeOptionalInstitutionCode,
} from '../src/validators/wallets.validator.js';

describe('v2.4 Wallet Institution & Card Number Validation', () => {
  it('accepts bank wallet with institutionCode and formatted 16-digit cardNumber', () => {
    const parsed = CreateWalletSchema.safeParse({
      name: 'BCA',
      type: 'bank',
      institutionCode: 'bca',
      cardNumber: '3745 6987 4096 3960',
      initialBalanceIdr: 500000,
      isDefault: true,
    });
    assert.equal(parsed.success, true);
    if (parsed.success) {
      assert.equal(normalizeOptionalInstitutionCode(parsed.data.institutionCode), 'bca');
      assert.equal(normalizeOptionalCardNumber(parsed.data.cardNumber), '3745698740963960');
    }
  });

  it('allows null or empty strings to clear optional institutionCode and cardNumber on update', () => {
    const emptyClear = UpdateWalletSchema.safeParse({
      institutionCode: '',
      cardNumber: '',
    });
    assert.equal(emptyClear.success, true);
    if (emptyClear.success) {
      assert.equal(normalizeOptionalInstitutionCode(emptyClear.data.institutionCode), null);
      assert.equal(normalizeOptionalCardNumber(emptyClear.data.cardNumber), null);
    }

    const nullClear = UpdateWalletSchema.safeParse({
      institutionCode: null,
      cardNumber: null,
    });
    assert.equal(nullClear.success, true);
    if (nullClear.success) {
      assert.equal(normalizeOptionalInstitutionCode(nullClear.data.institutionCode), null);
      assert.equal(normalizeOptionalCardNumber(nullClear.data.cardNumber), null);
    }
  });

  it('rejects non-numeric card numbers or card numbers shorter than 4 digits', () => {
    assert.equal(
      CreateWalletSchema.safeParse({
        name: 'Mandiri',
        type: 'bank',
        cardNumber: '123',
      }).success,
      false
    );

    assert.equal(
      CreateWalletSchema.safeParse({
        name: 'Mandiri',
        type: 'bank',
        cardNumber: '3745-ABCD-4096',
      }).success,
      false
    );
  });

  it('validates includeArchived query param and archive/unarchive patch payload', () => {
    assert.equal(WalletListQuerySchema.safeParse({}).success, true);
    assert.equal(WalletListQuerySchema.safeParse({ includeArchived: 'true' }).success, true);
    assert.equal(WalletListQuerySchema.safeParse({ includeArchived: 'false' }).success, true);
    assert.equal(WalletListQuerySchema.safeParse({ includeArchived: 'invalid' }).success, false);

    assert.equal(UpdateWalletSchema.safeParse({ isArchived: true }).success, true);
    assert.equal(UpdateWalletSchema.safeParse({ isArchived: false }).success, true);
  });
});
