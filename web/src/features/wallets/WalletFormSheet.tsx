import { useEffect, useId, useMemo, useState, type FormEvent } from 'react';
import { Check, Search } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError } from '../../lib/api';
import { formatThousandsInput, parseRupiahInput } from '../../lib/format';
import {
  CASH_CODE,
  CUSTOM_BANK_CODE,
  CUSTOM_EWALLET_CODE,
  findInstitutionByCode,
  getInstitutionsByType,
  resolveWalletInstitution,
} from '../../lib/institutions';
import type { WalletDTO, WalletType } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { WalletBrandBadge } from './WalletBrandBadge';

interface WalletFormSheetProps {
  open: boolean;
  editingWallet: WalletDTO | null;
  onClose: () => void;
  onSuccess: (title: string, message: string, wallet: WalletDTO) => void;
}

const TYPE_OPTIONS: Array<{ id: WalletType; label: string }> = [
  { id: 'bank', label: 'Bank' },
  { id: 'ewallet', label: 'E-Wallet' },
  { id: 'cash', label: 'Tunai' },
];

export function WalletFormSheet({
  open,
  editingWallet,
  onClose,
  onSuccess,
}: WalletFormSheetProps) {
  const { createWallet, updateWallet } = useFinanceStore();

  const [type, setType] = useState<WalletType>('bank');
  const [institutionCode, setInstitutionCode] = useState<string>('bca');
  const [searchQuery, setSearchQuery] = useState('');
  const [name, setName] = useState('');
  const [balanceInput, setBalanceInput] = useState('');
  const [cardNumber, setCardNumber] = useState('');
  const [isDefault, setIsDefault] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const searchId = useId();
  const nameId = useId();
  const balanceId = useId();
  const cardId = useId();

  const isEditing = Boolean(editingWallet);

  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    setSearchQuery('');

    if (editingWallet) {
      const resolved = resolveWalletInstitution(editingWallet);
      setType(editingWallet.type);
      setInstitutionCode(editingWallet.institutionCode ?? resolved.code);
      setName(editingWallet.name);
      setBalanceInput(formatThousandsInput(String(editingWallet.balanceIdr), true));
      setCardNumber(editingWallet.cardNumber ?? '');
      setIsDefault(editingWallet.isDefault);
    } else {
      setType('bank');
      setInstitutionCode('bca');
      setName('BCA');
      setBalanceInput('');
      setCardNumber('');
      setIsDefault(false);
    }
  }, [open, editingWallet]);

  const availableInstitutions = useMemo(() => {
    const base = getInstitutionsByType(type);
    const q = searchQuery.trim().toLowerCase();
    if (!q) return base;
    return base.filter(
      (item) =>
        item.displayName.toLowerCase().includes(q) ||
        item.shortMark.toLowerCase().includes(q)
    );
  }, [type, searchQuery]);

  const handleTypeChange = (nextType: WalletType) => {
    setType(nextType);
    setSearchQuery('');
    setErrorMessage(null);
    const list = getInstitutionsByType(nextType);
    const defaultInst = list[0]!;
    const currentInst = findInstitutionByCode(institutionCode);
    setInstitutionCode(defaultInst.code);

    if (!isEditing) {
      if (!name.trim() || (currentInst && name.trim() === currentInst.displayName)) {
        setName(
          defaultInst.code === CUSTOM_BANK_CODE || defaultInst.code === CUSTOM_EWALLET_CODE
            ? ''
            : defaultInst.displayName
        );
      }
    }
    if (nextType === 'cash') {
      setCardNumber('');
    }
  };

  const handleSelectInstitution = (code: string, displayName: string) => {
    const prevInst = findInstitutionByCode(institutionCode);
    setInstitutionCode(code);
    const isCustom = code === CUSTOM_BANK_CODE || code === CUSTOM_EWALLET_CODE;
    if (!isEditing) {
      if (!name.trim() || (prevInst && name.trim() === prevInst.displayName)) {
        setName(isCustom ? '' : displayName);
      }
    } else if (!name.trim()) {
      setName(isCustom ? '' : displayName);
    }
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmedName = name.trim();
    if (!trimmedName) {
      setErrorMessage('Nama dompet wajib diisi.');
      return;
    }

    const digitsOnly = cardNumber.replace(/\D/g, '');
    if (digitsOnly.length > 0 && (digitsOnly.length < 4 || digitsOnly.length > 19)) {
      setErrorMessage('Nomor rekening atau kartu harus 4 sampai 19 digit angka.');
      return;
    }

    setIsSubmitting(true);
    try {
      const normalizedInstCode =
        type === 'cash' ? CASH_CODE : institutionCode || null;

      if (editingWallet) {
        const updated = await updateWallet(editingWallet.id, {
          name: trimmedName,
          type,
          institutionCode: normalizedInstCode,
          cardNumber: type === 'cash' ? null : digitsOnly || null,
          isDefault,
        });
        onClose();
        onSuccess(
          'Dompet Diperbarui',
          `Perubahan pada dompet ${updated.name} berhasil disimpan.`,
          updated
        );
      } else {
        const initialBalanceIdr = parseRupiahInput(balanceInput, true);
        const created = await createWallet({
          name: trimmedName,
          type,
          institutionCode: normalizedInstCode,
          cardNumber: type === 'cash' ? null : digitsOnly || null,
          initialBalanceIdr,
          isDefault,
        });
        onClose();
        onSuccess(
          'Dompet Ditambahkan',
          `Dompet ${created.name} berhasil dibuat dan siap digunakan.`,
          created
        );
      }
    } catch (err) {
      if (err instanceof ApiClientError) {
        setErrorMessage(err.message);
      } else {
        setErrorMessage('Gagal menyimpan dompet. Silakan coba lagi.');
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={isEditing ? 'Edit Dompet' : 'Tambah Dompet'}
      subtitle={
        isEditing
          ? 'Perbarui nama, institusi, atau nomor rekening dompet.'
          : 'Pilih bank Indonesia, e-wallet, atau tunai untuk melacak saldo.'
      }
      footer={
        <button
          type="submit"
          form="wallet-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting
            ? 'Menyimpan...'
            : isEditing
              ? 'Simpan Perubahan'
              : 'Simpan Dompet'}
        </button>
      }
    >
      <form id="wallet-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        {/* Type Selector */}
        <div
          role="tablist"
          aria-label="Jenis dompet"
          className="grid grid-cols-3 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
        >
          {TYPE_OPTIONS.map((opt) => {
            const active = type === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => handleTypeChange(opt.id)}
                className={`h-10 rounded-full text-[13.5px] transition-all ${
                  active
                    ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
                    : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>

        {/* Institution Picker */}
        {type !== 'cash' && (
          <div className="space-y-2.5">
            <label
              htmlFor={searchId}
              className="block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Pilih {type === 'bank' ? 'Bank' : 'E-Wallet'}
            </label>

            <div className="kf-card flex h-11 items-center gap-2 rounded-xl px-3 focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
              <Search className="h-4 w-4 shrink-0 text-[var(--kf-text-secondary)]" aria-hidden="true" />
              <input
                id={searchId}
                type="search"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder={`Cari ${type === 'bank' ? 'bank' : 'e-wallet'}...`}
                className="w-full bg-transparent text-[14px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>

            <div className="grid max-h-[192px] grid-cols-2 gap-2 overflow-y-auto pr-0.5">
              {availableInstitutions.map((inst) => {
                const selected = institutionCode === inst.code;
                return (
                  <button
                    key={inst.code}
                    type="button"
                    onClick={() => handleSelectInstitution(inst.code, inst.displayName)}
                    className={`flex min-h-[46px] items-center gap-2 rounded-xl border px-2.5 py-2 text-left transition-colors ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/10 text-[var(--kf-text-primary)]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)] hover:bg-[var(--kf-bg-inset)]'
                    }`}
                  >
                    <WalletBrandBadge institution={inst} size="sm" />
                    <span className="min-w-0 flex-1 truncate text-[12.5px] font-semibold">
                      {inst.displayName}
                    </span>
                    {selected && (
                      <Check className="h-3.5 w-3.5 shrink-0 text-[var(--kf-accent-text)]" aria-hidden="true" />
                    )}
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Wallet Name */}
        <div>
          <label
            htmlFor={nameId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Dompet
          </label>
          <input
            id={nameId}
            type="text"
            value={name}
            onChange={(e) => setName(e.target.value)}
            maxLength={60}
            placeholder="Contoh: BCA Utama"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        {/* Initial Balance (Create only) */}
        {!isEditing && (
          <div>
            <label
              htmlFor={balanceId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Saldo Awal
            </label>
            <div className="kf-card flex h-12 items-center gap-2 rounded-[14px] px-3.5 focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
              <span className="text-[15px] font-semibold text-[var(--kf-text-secondary)]">Rp</span>
              <input
                id={balanceId}
                type="text"
                inputMode="numeric"
                value={balanceInput}
                onChange={(e) => setBalanceInput(formatThousandsInput(e.target.value, true))}
                placeholder="0"
                className="kf-tabular w-full bg-transparent text-[16px] font-semibold text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>
          </div>
        )}

        {/* Optional Card / Account Number */}
        {type !== 'cash' && (
          <div>
            <label
              htmlFor={cardId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Nomor Rekening / Kartu (Opsional)
            </label>
            <input
              id={cardId}
              type="text"
              inputMode="numeric"
              value={cardNumber}
              onChange={(e) => setCardNumber(e.target.value.replace(/[^\d\s-]/g, '').slice(0, 24))}
              placeholder="Contoh: 1234567890"
              className="kf-card kf-tabular h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
            <p className="mt-1 text-[12px] text-[var(--kf-text-secondary)]">
              Ditampilkan sebagai 4 digit terakhir (•••• 1234) pada kartu.
            </p>
          </div>
        )}

        {/* Default Wallet Toggle */}
        <div className="kf-card flex items-center justify-between gap-3 rounded-2xl px-4 py-3">
          <div>
            <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
              Jadikan Dompet Default
            </p>
            <p className="text-[12px] text-[var(--kf-text-secondary)]">
              Otomatis terpilih saat mencatat transaksi baru.
            </p>
          </div>
          <button
            type="button"
            role="switch"
            aria-checked={isDefault}
            aria-label="Jadikan Dompet Default"
            onClick={() => setIsDefault((prev) => !prev)}
            className={`relative inline-flex h-7 w-12 shrink-0 items-center rounded-full transition-colors ${
              isDefault ? 'bg-[#0A84FF]' : 'bg-[var(--kf-bg-pill-track)]'
            }`}
          >
            <span
              className={`inline-block h-5 w-5 transform rounded-full bg-white shadow transition-transform ${
                isDefault ? 'translate-x-6' : 'translate-x-1'
              }`}
            />
          </button>
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
