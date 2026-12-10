import { z } from '@hono/zod-openapi';
import { PositiveIdrSchema, SignedIdrSchema, UuidSchema } from './common.validator.js';

export const GroupDtoSchema = z
  .object({
    id: UuidSchema,
    name: z.string(),
    description: z.string().nullable(),
    inviteCode: z.string(),
    createdByUserId: UuidSchema,
    isArchived: z.boolean(),
    createdAt: z.string(),
  })
  .openapi('Group');

export const GroupMemberDtoSchema = z
  .object({
    id: UuidSchema,
    groupId: UuidSchema,
    userId: UuidSchema.nullable(),
    displayName: z.string(),
    role: z.enum(['admin', 'member']),
    isGuest: z.boolean(),
    isActive: z.boolean(),
    joinedAt: z.string(),
    leftAt: z.string().nullable(),
  })
  .openapi('GroupMember');

export const CreateGroupSchema = z
  .object({
    name: z.string().trim().min(1).max(80),
    description: z.string().trim().max(300).optional(),
    displayName: z.string().trim().min(1).max(60).optional(),
  })
  .openapi('CreateGroupRequest');

export const JoinGroupSchema = z
  .object({
    inviteCode: z.string().trim().length(6).toUpperCase(),
    displayName: z.string().trim().min(1).max(60).optional(),
  })
  .openapi('JoinGroupRequest');

export const AddGuestMemberSchema = z
  .object({
    displayName: z.string().trim().min(1).max(60),
  })
  .openapi('AddGuestMemberRequest');

export const GroupIdParamSchema = z.object({
  id: UuidSchema,
});

export const GroupMemberParamSchema = z.object({
  id: UuidSchema,
  memberId: UuidSchema,
});

export const GroupMemberStatusSchema = z.enum(['active', 'pending', 'inactive']);

export const GroupMemberManagementItemSchema = z
  .object({
    memberId: UuidSchema,
    groupId: UuidSchema,
    userId: UuidSchema.nullable(),
    displayName: z.string(),
    role: z.enum(['admin', 'member']),
    isGuest: z.boolean(),
    isActive: z.boolean(),
    status: GroupMemberStatusSchema,
    avatarUrl: z.string().nullable(),
    netBalanceIdr: SignedIdrSchema,
    joinedAt: z.string(),
    leftAt: z.string().nullable(),
  })
  .openapi('GroupMemberManagementItem');

export const GroupMembersManagementResponseSchema = z
  .object({
    groupId: UuidSchema,
    members: z.array(GroupMemberManagementItemSchema),
  })
  .openapi('GroupMembersManagementResponse');

export const RemoveGroupMemberResponseSchema = z
  .object({
    memberId: UuidSchema,
    action: z.enum(['deleted', 'deactivated']),
  })
  .openapi('RemoveGroupMemberResponse');

export const DeleteGroupResponseSchema = z
  .object({
    deleted: z.literal(true),
    groupId: UuidSchema,
    deletedAt: z.string(),
  })
  .openapi('DeleteGroupResponse');

export const GroupBalancesResponseSchema = z
  .object({
    groupId: UuidSchema,
    memberBalances: z.array(
      z.object({
        memberId: UuidSchema,
        userId: UuidSchema.nullable(),
        displayName: z.string(),
        isGuest: z.boolean(),
        isActive: z.boolean(),
        avatarUrl: z.string().nullable().optional(),
        paymentAccountInfo: z.string().nullable().optional(),
        netBalanceIdr: SignedIdrSchema,
      })
    ),
    simplifiedDebts: z.array(
      z.object({
        fromMemberId: UuidSchema,
        fromDisplayName: z.string(),
        toMemberId: UuidSchema,
        toDisplayName: z.string(),
        amountIdr: PositiveIdrSchema,
      })
    ),
  })
  .openapi('GroupBalancesResponse');
