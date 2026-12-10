import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  assertPasswordChangeAllowed,
  buildProfileUpdateFields,
} from '../src/services/account.service.js';
import { AppError } from '../src/services/errors.js';
import {
  ChangePasswordSchema,
  MAX_AVATAR_DATA_URL_LENGTH,
  UpdateMeSchema,
  isValidAvatarUrl,
} from '../src/validators/auth.validator.js';

describe('v2.2 Edit Informasi Profil (PATCH /api/v1/auth/me)', () => {
  it('accepts valid HTTPS URL, JPEG data URL, and null removal for avatarUrl', () => {
    const r2Result = UpdateMeSchema.safeParse({
      displayName: 'Zahri Ramadhan',
      phoneNumber: '081234567890',
      avatarUrl: 'https://cdn.kosflow.test/avatars/user-1.jpg',
    });
    assert.equal(r2Result.success, true);

    const dataUrl = 'data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/';
    const dataUrlResult = UpdateMeSchema.safeParse({
      avatarUrl: dataUrl,
    });
    assert.equal(dataUrlResult.success, true);

    const removeResult = UpdateMeSchema.safeParse({
      avatarUrl: null,
      phoneNumber: null,
    });
    assert.equal(removeResult.success, true);
  });

  it('rejects oversized base64 avatarUrl (> 160,000 chars) and unsafe URL schemes', () => {
    const oversized = `data:image/jpeg;base64,${'A'.repeat(MAX_AVATAR_DATA_URL_LENGTH)}`;
    const oversizedResult = UpdateMeSchema.safeParse({ avatarUrl: oversized });
    assert.equal(oversizedResult.success, false);

    assert.equal(isValidAvatarUrl('http://insecure.example.com/a.jpg'), false);
    assert.equal(isValidAvatarUrl('javascript:alert(1)'), false);
    assert.equal(isValidAvatarUrl('data:text/html;base64,PGgxPkhlbGxvPC9oMT4='), false);
  });

  it('normalizes trimmed displayName, optional phoneNumber, and empty-to-null clearing', () => {
    const now = new Date('2026-12-10T01:00:00Z');
    const updated = buildProfileUpdateFields(
      {
        displayName: '  Budi Santoso  ',
        phoneNumber: '  +62 812-3456-7890  ',
        avatarUrl: 'data:image/jpeg;base64,/9j/4AAQ',
      },
      now
    );

    assert.equal(updated.name, 'Budi Santoso');
    assert.equal(updated.phoneNumber, '+62 812-3456-7890');
    assert.equal(updated.avatarUrl, 'data:image/jpeg;base64,/9j/4AAQ');
    assert.equal(updated.updatedAt, now);

    const cleared = buildProfileUpdateFields({
      phoneNumber: '   ',
      avatarUrl: null,
    });
    assert.equal(cleared.phoneNumber, null);
    assert.equal(cleared.avatarUrl, null);
  });

  it('validates phoneNumber format safely while allowing empty string clearing', () => {
    assert.equal(UpdateMeSchema.safeParse({ phoneNumber: '' }).success, true);
    assert.equal(UpdateMeSchema.safeParse({ phoneNumber: '0812-3456-7890' }).success, true);
    assert.equal(UpdateMeSchema.safeParse({ phoneNumber: '123' }).success, false);
    assert.equal(UpdateMeSchema.safeParse({ phoneNumber: 'abc-not-phone' }).success, false);
  });
});

describe('v2.2 Change Password (POST /api/v1/auth/change-password)', () => {
  it('validates letter + digit complexity and minimum 8 chars for newPassword', () => {
    assert.equal(
      ChangePasswordSchema.safeParse({
        currentPassword: 'OldPassword1',
        newPassword: 'NewPassword2',
      }).success,
      true
    );

    // Too short
    assert.equal(
      ChangePasswordSchema.safeParse({
        currentPassword: 'OldPassword1',
        newPassword: 'Abc12',
      }).success,
      false
    );

    // Missing digit
    assert.equal(
      ChangePasswordSchema.safeParse({
        currentPassword: 'OldPassword1',
        newPassword: 'PasswordOnlyLetters',
      }).success,
      false
    );

    // Missing letter
    assert.equal(
      ChangePasswordSchema.safeParse({
        currentPassword: 'OldPassword1',
        newPassword: '1234567890',
      }).success,
      false
    );
  });

  it('blocks Apple-only accounts with 400 PasswordNotSet and wrong current password with 401 InvalidCurrentPassword', () => {
    assert.throws(
      () => assertPasswordChangeAllowed(false, false),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 400);
        assert.equal(err.code, 'PasswordNotSet');
        return true;
      }
    );

    assert.throws(
      () => assertPasswordChangeAllowed(true, false),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 401);
        assert.equal(err.code, 'InvalidCurrentPassword');
        return true;
      }
    );

    assert.doesNotThrow(() => assertPasswordChangeAllowed(true, true));
  });
});
