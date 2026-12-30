<script setup>
import { computed, onMounted, ref } from 'vue';
import {
  computeStandings,
  getPublicTournament,
  isPublicNicknameTaken,
  registerPublicPlayer,
  verifyPlayerLogin,
} from './rpcClient.js';

const slug = new URLSearchParams(window.location.search).get('slug') || '';
const loading = ref(true);
const loadError = ref('');
const tournament = ref(null);
const activeTab = ref('register');

// Registration form
const fullName = ref('');
const nickname = ref('');
const phone = ref('');
const playerPin = ref('');
const senderNumber = ref('');
const transactionRef = ref('');
const logoId = ref(0);
const nickTaken = ref(false);
const showConfirmModal = ref(false);
const submitMessage = ref('');
const submitOk = ref(false);
const submitting = ref(false);

// Player Login
const loginNick = ref('');
const loginPin = ref('');
const loginError = ref('');
const playerSession = ref(null);

// Leaderboard filter
const groupFilter = ref('all');

const takenSet = computed(() => new Set(tournament.value?.taken_logo_ids || []));
const availableLogos = computed(() =>
  Array.from({ length: 64 }, (_, i) => i).filter((i) => !takenSet.value.has(i)),
);
const standings = computed(() =>
  computeStandings(tournament.value?.players, tournament.value?.matches, groupFilter.value),
);
const playersById = computed(() => {
  const map = new Map();
  for (const p of tournament.value?.players || []) map.set(p.id, p);
  return map;
});

async function loadTournament() {
  if (!slug) {
    loadError.value = 'رابط البطولة يفتقد المعرّف العام (?slug=...).';
    loading.value = false;
    return;
  }
  loading.value = true;
  loadError.value = '';
  try {
    const data = await getPublicTournament(slug);
    if (!data) {
      loadError.value = 'البطولة غير موجودة أو تمت أرشفتها.';
    } else {
      tournament.value = data;
      if (availableLogos.value.length > 0) logoId.value = availableLogos.value[0];
    }
  } catch (e) {
    loadError.value = e.message || 'تعذر تحميل بيانات البطولة.';
  } finally {
    loading.value = false;
  }
}

async function checkNickname() {
  const clean = nickname.value.trim();
  if (!clean || !slug) {
    nickTaken.value = false;
    return;
  }
  try {
    nickTaken.value = Boolean(await isPublicNicknameTaken(slug, clean));
  } catch {
    nickTaken.value = false;
  }
}

async function openConfirm() {
  submitMessage.value = '';
  await checkNickname();
  if (nickTaken.value) {
    submitOk.value = false;
    submitMessage.value = 'اللقب مستخدم بالفعل داخل هذه البطولة.';
    return;
  }
  if (fullName.value.trim().length < 2 || nickname.value.trim().length < 2) {
    submitOk.value = false;
    submitMessage.value = 'الرجاء إدخال الاسم واللقب (حرفان على الأقل).';
    return;
  }
  if (playerPin.value.trim().length < 4) {
    submitOk.value = false;
    submitMessage.value = 'يرجى تعيين رمز دخول مكوّن من 4 أرقام/أحرف على الأقل لمتابعة حالتك.';
    return;
  }
  showConfirmModal.value = true;
}

async function confirmSubmit() {
  showConfirmModal.value = false;
  submitting.value = true;
  submitMessage.value = '';
  try {
    const res = await registerPublicPlayer({
      publicSlug: slug,
      fullName: fullName.value,
      nickname: nickname.value,
      phone: phone.value,
      logoId: logoId.value,
      senderNumber: senderNumber.value,
      transactionRef: transactionRef.value,
      playerPin: playerPin.value,
    });
    if (!res?.ok) {
      submitOk.value = false;
      submitMessage.value = res?.message || 'تعذّر إتمام التسجيل.';
      return;
    }
    submitOk.value = true;
    submitMessage.value =
      'تم استلام طلب تسجيلك بنجاح. حالتك الآن: بانتظار موافقة إدارة البطولة.';
    await loadTournament();
  } catch (e) {
    submitOk.value = false;
    submitMessage.value = e.message || 'حدث خطأ أثناء الإرسال.';
  } finally {
    submitting.value = false;
  }
}

async function handleLogin() {
  loginError.value = '';
  playerSession.value = null;
  try {
    const res = await verifyPlayerLogin({
      publicSlug: slug,
      nickname: loginNick.value,
      playerPin: loginPin.value,
    });
    if (!res?.ok) {
      loginError.value = res?.message || 'بيانات الدخول غير صحيحة.';
      return;
    }
    playerSession.value = res.player;
  } catch (e) {
    loginError.value = e.message || 'تعذّر تسجيل الدخول.';
  }
}

function approvalLabel(status) {
  if (status === 'approved') return 'معتمد ومفعّل ✅';
  if (status === 'rejected') return 'مرفوض';
  return 'بانتظار موافقة الإدارة';
}

onMounted(loadTournament);
</script>

<template>
  <main class="page">
    <header class="card">
      <h1>بوابة البطولات — Classico Pro</h1>
      <p v-if="tournament" class="muted">
        {{ tournament.title }} · {{ tournament.approved_players_count }} / {{ tournament.max_players }} لاعب معتمد
        · رسم الاشتراك: {{ ((tournament.entry_fee_piasters || 0) / 100).toFixed(2) }} ج
      </p>
      <div v-if="tournament" class="badge" :class="tournament.is_registration_open ? 'ok' : 'err'">
        {{ tournament.is_registration_open ? 'التسجيل مفتوح' : 'التسجيل مغلق' }}
      </div>
    </header>

    <div v-if="loading" class="card" role="status">جارٍ تحميل بيانات البطولة...</div>
    <div v-else-if="loadError" class="card" role="alert">
      <p class="badge err">{{ loadError }}</p>
    </div>

    <template v-else-if="tournament">
      <nav class="tabs" aria-label="أقسام البطولة">
        <button :class="{ primary: activeTab === 'register' }" @click="activeTab = 'register'">التسجيل</button>
        <button :class="{ primary: activeTab === 'login' }" @click="activeTab = 'login'">حالة اللاعب</button>
        <button :class="{ primary: activeTab === 'fixtures' }" @click="activeTab = 'fixtures'">المباريات</button>
        <button :class="{ primary: activeTab === 'standings' }" @click="activeTab = 'standings'">الترتيب</button>
      </nav>

      <!-- Register -->
      <section v-if="activeTab === 'register'" class="card">
        <h2>تسجيل لاعب جديد</h2>
        <p v-if="!tournament.is_registration_open" class="badge err">
          تم إغلاق باب التسجيل لهذه البطولة ولا يُقبل تسجيل متأخر.
        </p>
        <form v-else @submit.prevent="openConfirm">
          <div class="grid-2">
            <div>
              <label for="fullName">الاسم الكامل *</label>
              <input id="fullName" v-model="fullName" required />
            </div>
            <div>
              <label for="nickname">اللقب (يظهر في الجدول) *</label>
              <input id="nickname" v-model="nickname" required @blur="checkNickname" />
              <small v-if="nickTaken" style="color: var(--danger)">هذا اللقب مستخدم بالفعل!</small>
            </div>
            <div>
              <label for="phone">رقم الهاتف</label>
              <input id="phone" v-model="phone" type="tel" />
            </div>
            <div>
              <label for="pin">رمز الدخول الشخصي (4+ أحرف/أرقام) *</label>
              <input id="pin" v-model="playerPin" type="password" required minlength="4" />
            </div>
            <div>
              <label for="logo">الشعار المتاح</label>
              <select id="logo" v-model.number="logoId">
                <option v-for="i in availableLogos" :key="i" :value="i">شعار رقم {{ i }}</option>
              </select>
            </div>
            <div v-if="tournament.entry_fee_piasters > 0">
              <label for="sender">رقم المرسل (إنستاباي / محفظة)</label>
              <input id="sender" v-model="senderNumber" />
            </div>
            <div v-if="tournament.entry_fee_piasters > 0">
              <label for="txRef">رقم العملية المرجعي</label>
              <input id="txRef" v-model="transactionRef" />
            </div>
          </div>
          <p v-if="submitMessage" :class="submitOk ? 'badge ok' : 'badge err'" style="margin-top: 12px">
            {{ submitMessage }}
          </p>
          <div class="actions">
            <button type="submit" class="primary" :disabled="submitting || nickTaken">
              {{ submitting ? 'جارٍ الإرسال...' : 'مراجعة وإرسال التسجيل' }}
            </button>
          </div>
        </form>
      </section>

      <!-- Player Login (Fixes pending status badge bug!) -->
      <section v-if="activeTab === 'login'" class="card">
        <h2>متابعة حالة تسجيلك ومباراتك القادمة</h2>
        <form class="grid-2" @submit.prevent="handleLogin">
          <div>
            <label for="loginNick">اللقب</label>
            <input id="loginNick" v-model="loginNick" required />
          </div>
          <div>
            <label for="loginPin">رمز الدخول</label>
            <input id="loginPin" v-model="loginPin" type="password" required />
          </div>
          <div style="align-self: end">
            <button type="submit" class="primary">تسجيل الدخول</button>
          </div>
        </form>
        <p v-if="loginError" class="badge err" style="margin-top: 12px">{{ loginError }}</p>
        <div v-if="playerSession" class="card" style="margin-top: 14px">
          <h3>أهلاً، {{ playerSession.nickname }}</h3>
          <p>
            حالة الطلب:
            <span class="badge" :class="playerSession.approval_status === 'approved' ? 'ok' : (playerSession.approval_status === 'rejected' ? 'err' : 'warn')">
              {{ approvalLabel(playerSession.approval_status) }}
            </span>
          </p>
          <p v-if="playerSession.approval_status === 'pending'" class="muted">
            طلبك مسجّل وبانتظار مراجعة الإدارة؛ لن يظهر كمؤكد حتى تتم الموافقة.
          </p>
          <p v-if="playerSession.next_match" class="muted">
            مباراتك القادمة ضد: <strong>{{ playerSession.next_match.opponent_nickname || 'بانتظار الخصم' }}</strong>
            <span v-if="playerSession.next_match.referee_name"> — الحكم: {{ playerSession.next_match.referee_name }}</span>
          </p>
        </div>
      </section>

      <!-- Fixtures -->
      <section v-if="activeTab === 'fixtures'" class="card table-wrap">
        <h2>جدول المباريات والنتائج</h2>
        <table v-if="tournament.matches?.length">
          <thead>
            <tr>
              <th>المرحلة</th>
              <th>اللاعب A</th>
              <th>النتيجة</th>
              <th>اللاعب B</th>
              <th>الحكم</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="m in tournament.matches" :key="m.id">
              <td>{{ m.stage === 'group' ? `مج ${(m.group_index || 0) + 1}` : `ج ${m.round_number}` }}</td>
              <td>{{ playersById.get(m.player_a_id)?.nickname || (m.is_bye ? 'BYE' : '—') }}</td>
              <td>{{ m.is_completed ? `${m.score_a ?? 0} - ${m.score_b ?? 0}` : 'لم تُلعب' }}</td>
              <td>{{ playersById.get(m.player_b_id)?.nickname || (m.is_bye ? 'BYE' : '—') }}</td>
              <td>{{ m.referee_name || '—' }}</td>
            </tr>
          </tbody>
        </table>
        <p v-else class="muted">لم تُولَّد المباريات بعد.</p>
      </section>

      <!-- Standings -->
      <section v-if="activeTab === 'standings'" class="card">
        <div style="display: flex; gap: 12px; align-items: center; flex-wrap: wrap; margin-bottom: 10px">
          <h2 style="margin: 0">جدول الترتيب</h2>
          <select v-if="tournament.mode === 'groups_knockout'" v-model="groupFilter" style="width: auto" aria-label="تصفية المجموعة">
            <option value="all">كل المجموعات</option>
            <option v-for="g in (tournament.groups_count || 2)" :key="g" :value="String(g - 1)">المجموعة {{ g }}</option>
          </select>
        </div>
        <div class="table-wrap">
          <table v-if="standings.length">
            <thead>
              <tr><th>#</th><th>اللاعب</th><th>لعب</th><th>ف</th><th>ت</th><th>خ</th><th>فارق</th><th>نقاط</th></tr>
            </thead>
            <tbody>
              <tr v-for="(row, idx) in standings" :key="row.id">
                <td>{{ idx + 1 }}</td>
                <td>{{ row.nickname }}</td>
                <td>{{ row.played }}</td>
                <td>{{ row.wins }}</td>
                <td>{{ row.draws }}</td>
                <td>{{ row.losses }}</td>
                <td>{{ row.gf - row.ga }}</td>
                <td><strong>{{ row.points }}</strong></td>
              </tr>
            </tbody>
          </table>
          <p v-else class="muted">لا يوجد لاعبون معتمدون بعد.</p>
        </div>
      </section>
    </template>

    <!-- Confirmation Modal -->
    <div v-if="showConfirmModal" class="modal-backdrop" role="dialog" aria-modal="true" aria-labelledby="confirmTitle">
      <div class="modal">
        <h3 id="confirmTitle">تأكيد بيانات التسجيل</h3>
        <p>الاسم: <strong>{{ fullName }}</strong></p>
        <p>اللقب: <strong>{{ nickname }}</strong></p>
        <p class="muted">سيبقى طلبك بحالة «بانتظار موافقة الإدارة» حتى مراجعته.</p>
        <div class="actions">
          <button type="button" @click="showConfirmModal = false">رجوع للتعديل</button>
          <button type="button" class="primary" @click="confirmSubmit">تأكيد وإرسال</button>
        </div>
      </div>
    </div>
  </main>
</template>
