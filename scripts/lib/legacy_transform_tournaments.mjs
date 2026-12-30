// Transforms legacy tournaments & tournament payment history into clean v4 tables
// using safe random/deterministic `public_slug` (ZERO tenant_id/machine_id exposure!).

import {
  detUuid,
  egpToPiasters,
  normalizeIsoUtc,
  piastersToJsonInt,
} from './migration_utils.mjs';

function makeSafeSlug(tenantId, legId) {
  const shortHash = detUuid(tenantId, `slug:${legId}`).replace(/-/g, '').slice(0, 12);
  return `cp-${shortHash}`;
}

export function buildTournamentRows({
  legacy,
  tenantId,
  branchId,
  resolveUserId,
  nowIso,
}) {
  const rawTournaments = Array.isArray(legacy.classico_tournaments)
    ? legacy.classico_tournaments
    : [];
  const rawHistory = Array.isArray(legacy.classico_tournaments_history)
    ? legacy.classico_tournaments_history
    : [];

  const tournaments = [];
  const tournamentPlayers = [];
  const tournamentMatches = [];
  const tournamentPayments = [];
  const tournamentIdByLegacy = new Map();
  const playerIdByLegacy = new Map();

  for (let i = 0; i < rawTournaments.length; i++) {
    const t = rawTournaments[i];
    const legId = String(t.id || `tourn_${i}`);
    const id = detUuid(tenantId, `tournament:${legId}`);
    tournamentIdByLegacy.set(legId, id);

    const rawMode = String(t.type || t.mode || 'cup').toLowerCase();
    const mode = rawMode.includes('group')
      ? 'groups_knockout'
      : rawMode.includes('league')
        ? 'league'
        : 'cup';
    const rawStatus = String(t.status || 'registration').toLowerCase();
    const status = ['registration', 'running', 'knockout', 'completed', 'archived'].includes(rawStatus)
      ? rawStatus
      : 'registration';
    const maxPlayers = Math.min(64, Math.max(2, Number(t.maxPlayers || t.size || 8)));
    const rawGroups = Number(t.groupsCount || 0);
    const groupsCount = [2, 4, 8].includes(rawGroups) ? rawGroups : null;
    const rawPPG = Number(t.playersPerGroup || 0);
    const playersPerGroup = rawPPG >= 3 && rawPPG <= 6 ? rawPPG : null;
    const rawQual = Number(t.qualifiersCount || 0);
    const qualifiersCount = [2, 4, 8, 16, 32].includes(rawQual) ? rawQual : null;

    tournaments.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      public_slug: makeSafeSlug(tenantId, legId),
      title: String(t.name || t.title || 'بطولة').trim() || 'بطولة',
      mode,
      status,
      entry_fee_piasters: piastersToJsonInt(egpToPiasters(t.entryFee ?? t.fee ?? 0)),
      max_players: maxPlayers,
      groups_count: mode === 'groups_knockout' ? (groupsCount || 2) : null,
      players_per_group: mode === 'groups_knockout' ? (playersPerGroup || 4) : null,
      qualifiers_count: mode === 'groups_knockout' ? (qualifiersCount || 4) : null,
      prizes_json: Array.isArray(t.prizesList) ? t.prizesList : [],
      payment_methods_json: typeof t.paymentMethods === 'object' && t.paymentMethods ? t.paymentMethods : {},
      is_registration_open: status === 'registration',
      is_archived: status === 'archived',
      completed_at: t.completedAt ? normalizeIsoUtc(t.completedAt, nowIso) : null,
      legacy_id: legId,
      created_at: normalizeIsoUtc(t.createdAt, nowIso),
      updated_at: nowIso,
      deleted_at: null,
    });

    const players = Array.isArray(t.players) ? t.players : [];
    for (let pi = 0; pi < players.length; pi++) {
      const p = players[pi];
      const legPid = String(p.id || `p_${pi}`);
      const pid = detUuid(tenantId, `tplayer:${legId}:${legPid}`);
      playerIdByLegacy.set(`${legId}:${legPid}`, pid);
      const logoId = Math.min(63, Math.max(0, Number(p.logoId || 0)));
      const approval = p.isPendingApproval ? 'pending' : p.isRejected ? 'rejected' : 'approved';
      const paidP = egpToPiasters(p.paidAmount ?? p.paid ?? 0);
      const payStatus =
        paidP === 0n && egpToPiasters(t.entryFee ?? t.fee ?? 0) === 0n
          ? 'free'
          : p.paymentStatus === 'full'
            ? 'full'
            : paidP > 0n
              ? 'partial'
              : 'pending';
      tournamentPlayers.push({
        id: pid,
        tenant_id: tenantId,
        tournament_id: id,
        full_name: String(p.fullName || p.name || 'لاعب').trim() || 'لاعب',
        nickname: String(p.nickname || p.name || `لاعب ${pi + 1}`).trim(),
        phone: p.phone ? String(p.phone).trim() : null,
        logo_id: logoId,
        approval_status: approval,
        payment_status: payStatus,
        paid_piasters: piastersToJsonInt(paidP),
        sender_number: p.senderNumber ? String(p.senderNumber) : null,
        transaction_ref: p.transactionId ? String(p.transactionId) : null,
        player_token_hash: null,
        group_index: Number.isInteger(p.groupIndex) ? p.groupIndex : null,
        seed_order: pi + 1,
        created_at: normalizeIsoUtc(p.registeredAt || t.createdAt, nowIso),
        updated_at: nowIso,
        deleted_at: approval === 'rejected' ? nowIso : null,
      });
    }

    const matches = Array.isArray(t.matches) ? t.matches : [];
    for (let mi = 0; mi < matches.length; mi++) {
      const m = matches[mi];
      const legMid = String(m.id || `m_${mi}`);
      const stage = ['group', 'knockout', 'league'].includes(String(m.stage || ''))
        ? String(m.stage)
        : mode === 'league'
          ? 'league'
          : 'knockout';
      tournamentMatches.push({
        id: detUuid(tenantId, `tmatch:${legId}:${legMid}`),
        tenant_id: tenantId,
        tournament_id: id,
        stage,
        group_index: Number.isInteger(m.groupIndex) ? m.groupIndex : null,
        round_number: Math.max(1, Number(m.round || 1)),
        match_order: mi + 1,
        player_a_id: m.playerAId ? (playerIdByLegacy.get(`${legId}:${m.playerAId}`) ?? null) : null,
        player_b_id: m.playerBId ? (playerIdByLegacy.get(`${legId}:${m.playerBId}`) ?? null) : null,
        score_a: Number.isInteger(m.scoreA) ? m.scoreA : null,
        score_b: Number.isInteger(m.scoreB) ? m.scoreB : null,
        penalties_a: Number.isInteger(m.penaltiesA) ? m.penaltiesA : null,
        penalties_b: Number.isInteger(m.penaltiesB) ? m.penaltiesB : null,
        winner_id: m.winnerId ? (playerIdByLegacy.get(`${legId}:${m.winnerId}`) ?? null) : null,
        is_bye: Boolean(m.isBye),
        is_completed: Boolean(m.isCompleted || m.winnerId),
        referee_name: String(m.referee || '').trim(),
        next_match_id: null,
        next_match_slot: null,
        played_at: m.playedAt ? normalizeIsoUtc(m.playedAt, nowIso) : null,
        created_at: normalizeIsoUtc(t.createdAt, nowIso),
        updated_at: nowIso,
        deleted_at: null,
      });
    }
  }

  for (let i = 0; i < rawHistory.length; i++) {
    const h = rawHistory[i];
    const amtP = egpToPiasters(h.amount);
    if (amtP === 0n) continue;
    const tId = tournamentIdByLegacy.get(String(h.tournamentId || ''));
    const pId = playerIdByLegacy.get(`${h.tournamentId || ''}:${h.playerId || ''}`);
    if (!tId || !pId) continue;
    const rawMethod = String(h.method || 'cash').toLowerCase();
    const method = ['cash', 'instapay', 'wallet', 'refund'].includes(rawMethod)
      ? rawMethod
      : amtP < 0n
        ? 'refund'
        : 'cash';
    tournamentPayments.push({
      id: detUuid(tenantId, `tpay:${h.id || i}`),
      tenant_id: tenantId,
      tournament_id: tId,
      player_id: pId,
      amount_piasters: piastersToJsonInt(amtP),
      method,
      is_archived_sweep: Boolean(h.amountArchived && Number(h.amountArchived) >= Number(h.amount)),
      processed_by_user_id: resolveUserId(h.processedBy || h.user),
      notes: String(h.note || '').trim(),
      occurred_at: normalizeIsoUtc(h.timestamp, nowIso),
      created_at: normalizeIsoUtc(h.timestamp, nowIso),
      updated_at: nowIso,
    });
  }

  return { tournaments, tournamentPlayers, tournamentMatches, tournamentPayments };
}
