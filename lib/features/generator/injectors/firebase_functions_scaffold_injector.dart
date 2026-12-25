import 'dart:convert';

import '../../wizard/models/project_config.dart';
import '../presets/preset_file_helper.dart';

/// Synthesizes Firebase Cloud Functions v2 (TypeScript / Node 20) backend
/// starter for Multi-Tenant SaaS mode, plus cross-platform bootstrap scripts
/// (`scripts/bootstrap_saas.ps1` and `scripts/bootstrap_saas.sh`).
///
/// Strictly adheres to the Zero-Secret Policy: secrets are injected via
/// Firebase Secret Manager (`defineSecret`) and only placeholders are emitted
/// in `functions/.env.example`.
class FirebaseFunctionsScaffoldInjector {
  FirebaseFunctionsScaffoldInjector._();

  static Future<void> inject({
    required String projectRoot,
    required ProjectConfig config,
  }) async {
    final fb = config.firebaseConfig;
    if (!fb.enabled) return;

    final region =
        fb.region.trim().isEmpty ? 'southamerica-east1' : fb.region.trim();
    final tenantId = fb.resolvedTenantId(config.projectName);
    final projectId = fb.projectId.trim().isNotEmpty
        ? fb.projectId.trim()
        : tenantId.replaceAll('_', '-');

    if (fb.isMultiTenantSaas && fb.includeCloudFunctions) {
      await _writeFunctionsPackage(
        projectRoot: projectRoot,
        projectName: config.projectName,
        region: region,
        gateway: fb.billingGateway,
      );
    }

    await _writeBootstrapScripts(
      projectRoot: projectRoot,
      projectId: projectId,
      hasFunctions: fb.isMultiTenantSaas && fb.includeCloudFunctions,
      platforms: config.targetPlatforms.isEmpty
          ? const {'android', 'web'}
          : config.targetPlatforms,
    );
  }

  static Future<void> _writeFunctionsPackage({
    required String projectRoot,
    required String projectName,
    required String region,
    required BillingGateway gateway,
  }) async {
    const encoder = JsonEncoder.withIndent('  ');

    final packageJson = <String, dynamic>{
      'name': '${projectName}_functions',
      'description':
          'FLRD Multi-Tenant SaaS Cloud Functions v2 backend (Auth claims, LGPD slots mirror, FCM HTTP v1, Gemini AI Gateway, Billing Webhook).',
      'private': true,
      'scripts': {
        'build': 'tsc',
        'build:watch': 'tsc --watch',
        'serve': 'npm run build && firebase emulators:start --only functions',
        'deploy': 'firebase deploy --only functions',
        'logs': 'firebase functions:log',
      },
      'engines': {
        'node': '20',
      },
      'main': 'lib/index.js',
      'dependencies': {
        'firebase-admin': '^13.0.0',
        'firebase-functions': '^6.0.0',
      },
      'devDependencies': {
        'typescript': '^5.6.0',
      },
    };

    final tsConfig = <String, dynamic>{
      'compilerOptions': {
        'module': 'commonjs',
        'moduleResolution': 'node',
        'noImplicitReturns': true,
        'noUnusedLocals': true,
        'outDir': 'lib',
        'sourceMap': true,
        'strict': true,
        'target': 'es2022',
        'esModuleInterop': true,
        'skipLibCheck': true,
      },
      'compileOnSave': true,
      'include': ['src'],
    };

    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/package.json',
      content: '${encoder.convert(packageJson)}\n',
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/tsconfig.json',
      content: '${encoder.convert(tsConfig)}\n',
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/.gitignore',
      content: 'lib/\nnode_modules/\n.env\n.env.local\n*.log\n',
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/.env.example',
      content: _buildEnvExample(gateway),
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/README.md',
      content: _buildFunctionsReadme(region: region, gateway: gateway),
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'functions/src/index.ts',
      content: _buildIndexTs(region: region, gateway: gateway),
    );
  }

  static String _buildEnvExample(BillingGateway gateway) {
    final buffer = StringBuffer()
      ..writeln(
          '# Configure these values via Firebase Secret Manager (never commit real secrets):')
      ..writeln('#   firebase functions:secrets:set GEMINI_API_KEY')
      ..writeln('GEMINI_API_KEY=REPLACE_WITH_GEMINI_SECRET')
      ..writeln('GEMINI_MODEL=gemini-2.5-flash');
    if (gateway == BillingGateway.asaas || gateway == BillingGateway.both) {
      buffer
        ..writeln('')
        ..writeln('# Asaas (Brasil - Pix / Boleto / Cartão)')
        ..writeln('#   firebase functions:secrets:set ASAAS_WEBHOOK_TOKEN')
        ..writeln('ASAAS_WEBHOOK_TOKEN=REPLACE_WITH_ASAAS_WEBHOOK_TOKEN');
    }
    if (gateway == BillingGateway.stripe || gateway == BillingGateway.both) {
      buffer
        ..writeln('')
        ..writeln('# Stripe (Global)')
        ..writeln('#   firebase functions:secrets:set STRIPE_WEBHOOK_SECRET')
        ..writeln('STRIPE_WEBHOOK_SECRET=REPLACE_WITH_STRIPE_WEBHOOK_SECRET');
    }
    return buffer.toString();
  }

  static String _buildFunctionsReadme({
    required String region,
    required BillingGateway gateway,
  }) {
    final secretsCmds = <String>[
      'firebase functions:secrets:set GEMINI_API_KEY',
      if (gateway == BillingGateway.asaas || gateway == BillingGateway.both)
        'firebase functions:secrets:set ASAAS_WEBHOOK_TOKEN',
      if (gateway == BillingGateway.stripe || gateway == BillingGateway.both)
        'firebase functions:secrets:set STRIPE_WEBHOOK_SECRET',
    ].join('\n');

    return '''# Cloud Functions v2 (Multi-Tenant SaaS Backend)

Região padrão: `$region` • Gateway configurado: `${gateway.label}`

## Funções incluídas (`src/index.ts`)
- `createTenant` (callable): valida slug único em `/slugs/{slug}`, provisiona `/tenants/{tenantId}`, `public_profile/info`, `members/{uid}` (`owner`) e aplica custom claim `{ tenantId, role: 'owner' }`.
- `inviteMember` (callable): adiciona/atualiza membro da equipe (`owner`/`admin`/`staff`) preservando proteção contra escalação de privilégio.
- `switchActiveTenant` (callable): alterna o workspace ativo validando vínculo em `members/{uid}` e atualiza custom claims.
- `onBookingWritten` (Firestore trigger): espelha horários ocupados **sem PII** em `/tenants/{tenantId}/public_slots/{bookingId}` (LGPD).
- `onBookingRequestCreated` (Firestore trigger): envia push **FCM HTTP v1** no canal `high_importance_bookings` para `tenant_{tenantId}`.
- `aiGateway` (callable): valida JWT + `tenantId` + billing ativo, debita créditos atomicamente em transação Firestore (com estorno em falha HTTP) e chama Gemini via Secret Manager.
- `billingWebhook` (HTTP): webhook idempotente (${gateway.label}) com verificação criptográfica timing-safe e deduplicação por `billing_events/{eventId}`.

## Setup e Deploy
```bash
cd functions
npm install
npm run build

# Configure segredos no Secret Manager (sem gravar chaves no código ou Firestore)
$secretsCmds

firebase deploy --only functions
```
''';
  }

  static String _buildIndexTs({
    required String region,
    required BillingGateway gateway,
  }) {
    final includeAsaas =
        gateway == BillingGateway.asaas || gateway == BillingGateway.both;
    final includeStripe =
        gateway == BillingGateway.stripe || gateway == BillingGateway.both;

    final secretDecls = StringBuffer()
      ..writeln("const geminiApiKey = defineSecret('GEMINI_API_KEY');");
    final webhookSecrets = <String>[];
    if (includeAsaas) {
      secretDecls.writeln(
        "const asaasWebhookToken = defineSecret('ASAAS_WEBHOOK_TOKEN');",
      );
      webhookSecrets.add('asaasWebhookToken');
    }
    if (includeStripe) {
      secretDecls.writeln(
        "const stripeWebhookSecret = defineSecret('STRIPE_WEBHOOK_SECRET');",
      );
      webhookSecrets.add('stripeWebhookSecret');
    }

    final gatewayHelpers = StringBuffer();
    if (includeAsaas) {
      gatewayHelpers.writeln('''
function parseAsaasEvent(req: {
  headers: Record<string, string | string[] | undefined>;
  body: Record<string, unknown>;
}): NormalizedBillingEvent | null {
  const rawHeader = req.headers['asaas-access-token'];
  const provided = Array.isArray(rawHeader) ? rawHeader[0] : rawHeader;
  const expected = asaasWebhookToken.value();
  if (!provided || !expected || !safeEquals(provided, expected)) {
    throw new Error('INVALID_SIGNATURE');
  }

  const eventType = String(req.body?.event ?? '');
  const payment = (req.body?.payment ?? req.body?.subscription ?? {}) as Record<string, unknown>;
  const externalRef = String(payment.externalReference ?? req.body?.externalReference ?? '').trim();
  const [tenantId, rawPlan] = externalRef.split(':');
  if (!tenantId || !TENANT_ID_REGEX.test(tenantId)) {
    return null;
  }

  const plan = normalizePlan(rawPlan);
  const eventId = `asaas_\${String(req.body?.id ?? payment.id ?? Date.now())}_\${eventType}`;
  if (
    eventType === 'PAYMENT_CONFIRMED' ||
    eventType === 'PAYMENT_RECEIVED' ||
    eventType === 'SUBSCRIPTION_CREATED'
  ) {
    return { provider: 'asaas', eventId, tenantId, plan, status: 'active' };
  }
  if (eventType === 'PAYMENT_OVERDUE') {
    return { provider: 'asaas', eventId, tenantId, plan, status: 'past_due' };
  }
  if (eventType === 'SUBSCRIPTION_DELETED' || eventType === 'PAYMENT_REFUNDED') {
    return { provider: 'asaas', eventId, tenantId, plan, status: 'cancelled' };
  }
  return null;
}
''');
    }

    if (includeStripe) {
      gatewayHelpers.writeln('''
function verifyStripeSignature(rawBody: Buffer, sigHeader: string, secret: string): boolean {
  const parts = Object.fromEntries(
    sigHeader.split(',').map((item) => {
      const idx = item.indexOf('=');
      return idx > 0 ? [item.slice(0, idx).trim(), item.slice(idx + 1).trim()] : ['', ''];
    }),
  );
  const timestamp = Number(parts['t'] ?? 0);
  const signature = parts['v1'] ?? '';
  if (!timestamp || !signature) return false;
  const ageSeconds = Math.abs(Math.floor(Date.now() / 1000) - timestamp);
  if (ageSeconds > 300) return false;

  const payload = `\${timestamp}.\${rawBody.toString('utf8')}`;
  const computed = crypto.createHmac('sha256', secret).update(payload, 'utf8').digest('hex');
  return safeEquals(computed, signature);
}

function parseStripeEvent(req: {
  headers: Record<string, string | string[] | undefined>;
  rawBody: Buffer;
  body: Record<string, unknown>;
}): NormalizedBillingEvent | null {
  const rawSig = req.headers['stripe-signature'];
  const sigHeader = Array.isArray(rawSig) ? rawSig[0] : rawSig;
  const secret = stripeWebhookSecret.value();
  if (!sigHeader || !secret || !verifyStripeSignature(req.rawBody, sigHeader, secret)) {
    throw new Error('INVALID_SIGNATURE');
  }

  const eventType = String(req.body?.type ?? '');
  const dataObj = ((req.body?.data as Record<string, unknown> | undefined)?.object ?? {}) as Record<string, unknown>;
  const metadata = (dataObj.metadata ?? {}) as Record<string, unknown>;
  const tenantId = String(metadata.tenantId ?? dataObj.client_reference_id ?? '').trim();
  if (!tenantId || !TENANT_ID_REGEX.test(tenantId)) {
    return null;
  }

  const plan = normalizePlan(String(metadata.plan ?? 'pro'));
  const eventId = `stripe_\${String(req.body?.id ?? Date.now())}`;
  if (eventType === 'checkout.session.completed' || eventType === 'invoice.paid') {
    return { provider: 'stripe', eventId, tenantId, plan, status: 'active' };
  }
  if (eventType === 'invoice.payment_failed') {
    return { provider: 'stripe', eventId, tenantId, plan, status: 'past_due' };
  }
  if (eventType === 'customer.subscription.deleted') {
    return { provider: 'stripe', eventId, tenantId, plan, status: 'cancelled' };
  }
  return null;
}
''');
    }

    final routerBranch = switch (gateway) {
      BillingGateway.asaas => '''
      normalized = parseAsaasEvent(req);''',
      BillingGateway.stripe => '''
      normalized = parseStripeEvent(req);''',
      BillingGateway.both => '''
      const providerQuery = String(req.query.provider ?? '').toLowerCase();
      if (providerQuery === 'stripe' || req.headers['stripe-signature']) {
        normalized = parseStripeEvent(req);
      } else if (providerQuery === 'asaas' || req.headers['asaas-access-token']) {
        normalized = parseAsaasEvent(req);
      } else {
        res.status(400).json({ error: 'Unknown billing provider header or query (?provider=asaas|stripe).' });
        return;
      }''',
    };

    return '''import * as crypto from 'node:crypto';
import * as admin from 'firebase-admin';
import { onCall, onRequest, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentCreated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { defineSecret } from 'firebase-functions/params';

admin.initializeApp();

const db = admin.firestore();
const auth = admin.auth();
const messaging = admin.messaging();

const REGION = '${_escapeTs(region)}';
const SLUG_REGEX = /^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]\$/;
const TENANT_ID_REGEX = /^[a-z0-9][a-z0-9_-]{1,62}\$/;
const HEX_COLOR_REGEX = /^#[0-9A-Fa-f]{6}\$/;

${secretDecls.toString().trimRight()}

type BillingPlan = 'starter' | 'pro' | 'studio' | 'enterprise';
type BillingStatus = 'active' | 'trial' | 'past_due' | 'paused' | 'cancelled';
type TenantRole = 'owner' | 'admin' | 'staff';

interface NormalizedBillingEvent {
  provider: 'asaas' | 'stripe';
  eventId: string;
  tenantId: string;
  plan: BillingPlan;
  status: BillingStatus;
}

const PLAN_ALLOWANCE: Record<BillingPlan, number> = {
  starter: 150,
  pro: 600,
  studio: 1800,
  enterprise: 10000,
};

function normalizePlan(raw: string | undefined): BillingPlan {
  const val = (raw ?? '').trim().toLowerCase();
  if (val === 'pro' || val === 'studio' || val === 'enterprise') return val;
  return 'starter';
}

function safeEquals(a: string, b: string): boolean {
  const bufA = Buffer.from(a, 'utf8');
  const bufB = Buffer.from(b, 'utf8');
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

async function setTenantClaims(
  uid: string,
  tenantId: string,
  role: TenantRole,
): Promise<void> {
  const record = await auth.getUser(uid);
  const existing = (record.customClaims ?? {}) as Record<string, unknown>;
  await auth.setCustomUserClaims(uid, {
    ...existing,
    tenantId,
    role,
  });
}

// =============================================================================
// 1. Multi-Tenant Provisioning & Custom Claims RBAC
// =============================================================================

export const createTenant = onCall({ region: REGION }, async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Faça login para criar um workspace.');
  }
  const uid = request.auth.uid;
  const email = String(request.auth.token.email ?? '');
  const displayName = String(request.data?.ownerName ?? request.auth.token.name ?? 'Proprietário').trim().slice(0, 120);
  const businessName = String(request.data?.businessName ?? '').trim().slice(0, 120);
  const nicheLabel = String(request.data?.nicheLabel ?? 'Serviços').trim().slice(0, 80);
  const rawSlug = String(request.data?.slug ?? '').trim().toLowerCase();
  const primaryHex = HEX_COLOR_REGEX.test(String(request.data?.primaryHex ?? ''))
    ? String(request.data.primaryHex).toUpperCase()
    : '#9E6B5B';

  if (businessName.length < 2) {
    throw new HttpsError('invalid-argument', 'Informe o nome da empresa (mínimo 2 caracteres).');
  }
  if (!SLUG_REGEX.test(rawSlug)) {
    throw new HttpsError(
      'invalid-argument',
      'Slug inválido. Use 3-50 caracteres minúsculos (a-z, 0-9 e hífen).',
    );
  }

  const tenantId = rawSlug.replace(/-/g, '_');
  const nowIso = new Date().toISOString();
  const slugRef = db.collection('slugs').doc(rawSlug);
  const tenantRef = db.collection('tenants').doc(tenantId);
  const publicProfileRef = tenantRef.collection('public_profile').doc('info');
  const memberRef = tenantRef.collection('members').doc(uid);
  const userRef = db.collection('users').doc(uid);

  await db.runTransaction(async (tx) => {
    const slugSnap = await tx.get(slugRef);
    if (slugSnap.exists) {
      throw new HttpsError('already-exists', `O link /#/s/\${rawSlug}/agendar já está em uso.`);
    }

    tx.set(slugRef, {
      slug: rawSlug,
      tenantId,
      active: true,
      createdAt: nowIso,
    });

    tx.set(tenantRef, {
      profile: {
        businessName,
        ownerName: displayName,
        assistantName: 'Assistente',
        phone: String(request.data?.phone ?? '').trim().slice(0, 40),
        workStartHour: 9,
        workEndHour: 19,
        voiceEnabled: true,
        geminiApiKey: '', // ZERO-SECRET POLICY
      },
      billing: {
        plan: 'starter',
        status: 'trial',
        monthlyAllowance: 50,
        creditsRemaining: 50,
        extraCredits: 0,
        lastPaymentDate: null,
        nextDueDate: new Date(Date.now() + 14 * 86400_000).toISOString(),
        ledger: [],
      },
      brandingOverride: {
        businessName,
        primaryHex,
        slug: rawSlug,
      },
      seededAt: nowIso,
      updatedAt: nowIso,
    });

    tx.set(publicProfileRef, {
      businessName,
      primaryHex,
      nicheLabel,
      slug: rawSlug,
      workStartHour: 9,
      workEndHour: 19,
      updatedAt: nowIso,
    });

    tx.set(memberRef, {
      uid,
      email,
      displayName,
      role: 'owner',
      active: true,
      commissionPct: 0,
      invitedAt: nowIso,
    });

    tx.set(
      userRef,
      {
        uid,
        email,
        displayName,
        activeTenantId: tenantId,
        tenantRoles: { [tenantId]: 'owner' },
        updatedAt: nowIso,
      },
      { merge: true },
    );
  });

  await setTenantClaims(uid, tenantId, 'owner');
  return { tenantId, slug: rawSlug, role: 'owner' };
});

export const inviteMember = onCall({ region: REGION }, async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Autenticação obrigatória.');
  }
  const callerTenantId = String(request.auth.token.tenantId ?? '');
  const callerRole = String(request.auth.token.role ?? '');
  if (!callerTenantId || !['owner', 'admin'].includes(callerRole)) {
    throw new HttpsError('permission-denied', 'Apenas owner ou admin pode convidar membros.');
  }

  const email = String(request.data?.email ?? '').trim().toLowerCase();
  const displayName = String(request.data?.displayName ?? email.split('@')[0] ?? 'Membro').trim().slice(0, 120);
  const rawRole = String(request.data?.role ?? 'staff').trim().toLowerCase();
  const role: TenantRole = rawRole === 'owner' || rawRole === 'admin' ? rawRole : 'staff';
  const commissionPct = Math.max(0, Math.min(100, Number(request.data?.commissionPct ?? 0)));

  if (!email.includes('@')) {
    throw new HttpsError('invalid-argument', 'Informe um e-mail válido.');
  }
  if (role === 'owner' && callerRole !== 'owner') {
    throw new HttpsError('permission-denied', 'Apenas um owner pode promover outro owner.');
  }

  let targetUid: string;
  try {
    const userRecord = await auth.getUserByEmail(email);
    targetUid = userRecord.uid;
  } catch {
    throw new HttpsError(
      'not-found',
      'Peça para o profissional criar uma conta no app com este e-mail antes de vincular.',
    );
  }

  const nowIso = new Date().toISOString();
  const batch = db.batch();
  batch.set(
    db.collection('tenants').doc(callerTenantId).collection('members').doc(targetUid),
    {
      uid: targetUid,
      email,
      displayName,
      role,
      active: true,
      commissionPct,
      invitedAt: nowIso,
    },
    { merge: true },
  );
  batch.set(
    db.collection('users').doc(targetUid),
    {
      uid: targetUid,
      email,
      displayName,
      tenantRoles: { [callerTenantId]: role },
      updatedAt: nowIso,
    },
    { merge: true },
  );
  await batch.commit();

  return { uid: targetUid, tenantId: callerTenantId, role };
});

export const switchActiveTenant = onCall({ region: REGION }, async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Autenticação obrigatória.');
  }
  const uid = request.auth.uid;
  const targetTenantId = String(request.data?.tenantId ?? '').trim();
  if (!TENANT_ID_REGEX.test(targetTenantId)) {
    throw new HttpsError('invalid-argument', 'tenantId inválido.');
  }

  const memberSnap = await db
    .collection('tenants')
    .doc(targetTenantId)
    .collection('members')
    .doc(uid)
    .get();
  const member = memberSnap.data();
  if (!memberSnap.exists || !member || member.active === false) {
    throw new HttpsError('permission-denied', 'Você não possui acesso ativo a este workspace.');
  }

  const role: TenantRole =
    member.role === 'owner' || member.role === 'admin' ? member.role : 'staff';
  await setTenantClaims(uid, targetTenantId, role);
  await db.collection('users').doc(uid).set(
    { activeTenantId: targetTenantId, updatedAt: new Date().toISOString() },
    { merge: true },
  );
  return { tenantId: targetTenantId, role };
});

// =============================================================================
// 2. LGPD Public Slots Mirror & FCM HTTP v1 Booking Push
// =============================================================================

export const onBookingWritten = onDocumentWritten(
  { document: 'tenants/{tenantId}/bookings/{bookingId}', region: REGION },
  async (event) => {
    const { tenantId, bookingId } = event.params;
    const slotRef = db
      .collection('tenants')
      .doc(tenantId)
      .collection('public_slots')
      .doc(bookingId);

    const after = event.data?.after.data();
    const status = String(after?.status ?? '');
    if (!after || (status !== 'confirmed' && status !== 'pending')) {
      await slotRef.delete().catch(() => undefined);
      return;
    }

    // Zero-PII anonymized occupancy mirror for /#/s/{slug}/agendar
    await slotRef.set({
      id: bookingId,
      dateTime: String(after.dateTime ?? ''),
      durationMinutes: Number(after.durationMinutes ?? 60),
    });
  },
);

export const onBookingRequestCreated = onDocumentCreated(
  { document: 'tenants/{tenantId}/booking_requests/{requestId}', region: REGION },
  async (event) => {
    const { tenantId, requestId } = event.params;
    const data = event.data?.data();
    if (!data) return;

    const serviceName = String(data.serviceName ?? 'Atendimento');
    const customerName = String(data.customerName ?? 'Novo cliente');

    await messaging.send({
      topic: `tenant_\${tenantId}`,
      notification: {
        title: 'Novo pedido de agendamento',
        body: `\${customerName} solicitou \${serviceName}. Toque para aprovar.`,
      },
      data: {
        tenantId,
        requestId,
        type: 'booking_request',
      },
      android: {
        priority: 'high',
        notification: {
          channelId: 'high_importance_bookings',
          sound: 'default',
        },
      },
    });
  },
);

// =============================================================================
// 3. Server-Side Gemini AI Gateway (Zero-Secret + Atomic Credits)
// =============================================================================

export const aiGateway = onCall(
  { region: REGION, secrets: [geminiApiKey] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Autenticação obrigatória.');
    }
    const tenantId = String(request.auth.token.tenantId ?? '');
    if (!TENANT_ID_REGEX.test(tenantId)) {
      throw new HttpsError('permission-denied', 'Nenhum workspace ativo no token.');
    }

    const prompt = String(request.data?.prompt ?? '').trim();
    const actionLabel = String(request.data?.action ?? 'Consulta IA').trim().slice(0, 60);
    const cost = Math.max(1, Math.min(20, Math.round(Number(request.data?.cost ?? 1))));
    if (!prompt || prompt.length > 8000) {
      throw new HttpsError('invalid-argument', 'Prompt inválido (1..8000 caracteres).');
    }

    const tenantRef = db.collection('tenants').doc(tenantId);
    const entryId = `ai_\${Date.now()}_\${crypto.randomBytes(3).toString('hex')}`;
    let debitedFrom: 'monthly' | 'extra' = 'monthly';

    // Atomic credit debit before calling external API
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(tenantRef);
      const data = snap.data();
      const billing = (data?.billing ?? {}) as Record<string, unknown>;
      const status = String(billing.status ?? 'cancelled');
      if (status !== 'active' && status !== 'trial') {
        throw new HttpsError(
          'failed-precondition',
          'Assinatura inativa. Regularize o plano para usar a IA.',
        );
      }

      const monthly = Number(billing.creditsRemaining ?? 0);
      const extra = Number(billing.extraCredits ?? 0);
      if (monthly + extra < cost) {
        throw new HttpsError(
          'resource-exhausted',
          'Créditos de IA insuficientes neste ciclo.',
        );
      }

      const nextMonthly = monthly >= cost ? monthly - cost : 0;
      const overflow = monthly >= cost ? 0 : cost - monthly;
      debitedFrom = overflow > 0 ? 'extra' : 'monthly';
      const nextExtra = Math.max(0, extra - overflow);

      const currentLedger = Array.isArray(billing.ledger) ? billing.ledger : [];
      const nextLedger = [
        {
          id: entryId,
          date: new Date().toISOString(),
          action: actionLabel,
          creditsUsed: cost,
          uid: request.auth?.uid ?? '',
        },
        ...currentLedger,
      ].slice(0, 50); // Matches Firestore rule cap `isValidList(billing.ledger, 50)`

      tx.update(tenantRef, {
        'billing.creditsRemaining': nextMonthly,
        'billing.extraCredits': nextExtra,
        'billing.ledger': nextLedger,
        updatedAt: new Date().toISOString(),
      });
    });

    const model = process.env.GEMINI_MODEL || 'gemini-2.5-flash';
    const url = `https://generativelanguage.googleapis.com/v1beta/models/\${encodeURIComponent(model)}:generateContent?key=\${encodeURIComponent(geminiApiKey.value())}`;

    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
        }),
      });
      if (!response.ok) {
        throw new Error(`Gemini HTTP \${response.status}`);
      }
      const payload = (await response.json()) as {
        candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
      };
      const text = payload.candidates?.[0]?.content?.parts?.[0]?.text?.trim() ?? '';
      return { text, creditsUsed: cost, source: debitedFrom };
    } catch (err) {
      // Automatic refund on upstream failure
      await tenantRef.update({
        'billing.creditsRemaining': admin.firestore.FieldValue.increment(cost),
        updatedAt: new Date().toISOString(),
      });
      throw new HttpsError('unavailable', `Falha no gateway Gemini: \${String(err)}`);
    }
  },
);

// =============================================================================
// 4. Pluggable Billing Webhook (${gateway.label})
// =============================================================================

${gatewayHelpers.toString().trimRight()}

async function applyBillingUpdate(event: NormalizedBillingEvent): Promise<boolean> {
  const dedupRef = db.collection('billing_events').doc(event.eventId);
  const tenantRef = db.collection('tenants').doc(event.tenantId);
  const nowIso = new Date().toISOString();
  const allowance = PLAN_ALLOWANCE[event.plan];

  return db.runTransaction(async (tx) => {
    const existing = await tx.get(dedupRef);
    if (existing.exists) return false;

    const tenantSnap = await tx.get(tenantRef);
    if (!tenantSnap.exists) return false;

    const updates: Record<string, unknown> = {
      'billing.plan': event.plan,
      'billing.status': event.status,
      'billing.monthlyAllowance': allowance,
      updatedAt: nowIso,
    };

    if (event.status === 'active') {
      updates['billing.creditsRemaining'] = allowance;
      updates['billing.lastPaymentDate'] = nowIso;
      updates['billing.nextDueDate'] = new Date(Date.now() + 30 * 86400_000).toISOString();
    }

    tx.update(tenantRef, updates);
    tx.set(dedupRef, {
      ...event,
      processedAt: nowIso,
    });
    return true;
  });
}

export const billingWebhook = onRequest(
  { region: REGION, secrets: [${webhookSecrets.join(', ')}] },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.status(405).json({ error: 'Method Not Allowed' });
      return;
    }

    try {
      let normalized: NormalizedBillingEvent | null = null;
$routerBranch
      if (!normalized) {
        res.status(200).json({ ignored: true });
        return;
      }

      const applied = await applyBillingUpdate(normalized);
      res.status(200).json({ ok: true, applied, eventId: normalized.eventId });
    } catch (err) {
      if (err instanceof Error && err.message === 'INVALID_SIGNATURE') {
        res.status(401).json({ error: 'Invalid webhook signature/token.' });
        return;
      }
      res.status(500).json({ error: 'Webhook processing failed.' });
    }
  },
);
''';
  }

  static Future<void> _writeBootstrapScripts({
    required String projectRoot,
    required String projectId,
    required bool hasFunctions,
    required Set<String> platforms,
  }) async {
    final sortedPlatforms = platforms.toList()..sort();
    final platformsCsv = sortedPlatforms.join(',');

    final ps1 = '''#!/usr/bin/env pwsh
<#
.SYNOPSIS
  Bootstrap e deploy completo do SaaS gerado pelo FLRD.
.EXAMPLE
  .\\scripts\\bootstrap_saas.ps1 -ProjectId $projectId
  .\\scripts\\bootstrap_saas.ps1 -ProjectId $projectId -DryRunOnly
#>
param(
  [string]\$ProjectId = "$projectId",
  [switch]\$SkipFunctions,
  [switch]\$DryRunOnly
)

\$ErrorActionPreference = "Stop"

Write-Host "==> 1/5 flutter pub get" -ForegroundColor Cyan
flutter pub get

Write-Host "==> 2/5 flutterfire configure (--project=\$ProjectId)" -ForegroundColor Cyan
if (Get-Command flutterfire -ErrorAction SilentlyContinue) {
  flutterfire configure --project="\$ProjectId" --platforms="$platformsCsv" --yes
} else {
  Write-Warning "flutterfire CLI não encontrado. Instale com: dart pub global activate flutterfire_cli"
}

Write-Host "==> 3/5 Validando firestore.rules (--dry-run)" -ForegroundColor Cyan
firebase deploy --project="\$ProjectId" --only firestore:rules --dry-run

${hasFunctions ? r'''if (-not $SkipFunctions -and (Test-Path "functions/package.json")) {
  Write-Host "==> 4/5 Instalando e compilando Cloud Functions (TypeScript)" -ForegroundColor Cyan
  npm --prefix functions install
  npm --prefix functions run build
} else {
  Write-Host "==> 4/5 Pulando build de Cloud Functions" -ForegroundColor DarkGray
}''' : 'Write-Host "==> 4/5 Cloud Functions desabilitadas neste projeto" -ForegroundColor DarkGray'}

Write-Host "==> 5/5 Compilando Flutter Web (release)" -ForegroundColor Cyan
flutter build web --release

if (\$DryRunOnly) {
  Write-Host "Dry-run concluído com sucesso! Nenhum deploy remoto foi executado." -ForegroundColor Green
  exit 0
}

\$targets = "firestore:rules,firestore:indexes,hosting"
${hasFunctions ? r'''if (-not $SkipFunctions -and (Test-Path "functions/package.json")) {
  $targets = "$targets,functions"
}''' : ''}
Write-Host "==> Publicando no Firebase (\$targets)..." -ForegroundColor Green
firebase deploy --project="\$ProjectId" --only "\$targets"
''';

    final sh = '''#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="$projectId"
SKIP_FUNCTIONS=false
DRY_RUN_ONLY=false

while [[ \$# -gt 0 ]]; do
  case "\$1" in
    --project) PROJECT_ID="\$2"; shift 2 ;;
    --skip-functions) SKIP_FUNCTIONS=true; shift ;;
    --dry-run-only) DRY_RUN_ONLY=true; shift ;;
    *) echo "Uso: \$0 [--project <id>] [--skip-functions] [--dry-run-only]"; exit 1 ;;
  esac
done

echo "==> 1/5 flutter pub get"
flutter pub get

echo "==> 2/5 flutterfire configure (--project=\$PROJECT_ID)"
if command -v flutterfire >/dev/null 2>&1; then
  flutterfire configure --project="\$PROJECT_ID" --platforms="$platformsCsv" --yes
else
  echo "AVISO: flutterfire CLI não encontrado. Instale com: dart pub global activate flutterfire_cli"
fi

echo "==> 3/5 Validando firestore.rules (--dry-run)"
firebase deploy --project="\$PROJECT_ID" --only firestore:rules --dry-run

${hasFunctions ? '''if [[ "\$SKIP_FUNCTIONS" == "false" && -f "functions/package.json" ]]; then
  echo "==> 4/5 Instalando e compilando Cloud Functions (TypeScript)"
  npm --prefix functions install
  npm --prefix functions run build
else
  echo "==> 4/5 Pulando build de Cloud Functions"
fi''' : 'echo "==> 4/5 Cloud Functions desabilitadas neste projeto"'}

echo "==> 5/5 Compilando Flutter Web (release)"
flutter build web --release

if [[ "\$DRY_RUN_ONLY" == "true" ]]; then
  echo "Dry-run concluído com sucesso! Nenhum deploy remoto foi executado."
  exit 0
fi

TARGETS="firestore:rules,firestore:indexes,hosting"
${hasFunctions ? '''if [[ "\$SKIP_FUNCTIONS" == "false" && -f "functions/package.json" ]]; then
  TARGETS="\${TARGETS},functions"
fi''' : ''}
echo "==> Publicando no Firebase (\$TARGETS)..."
firebase deploy --project="\$PROJECT_ID" --only "\$TARGETS"
''';

    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'scripts/bootstrap_saas.ps1',
      content: ps1,
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'scripts/bootstrap_saas.sh',
      content: sh,
    );
  }

  static String _escapeTs(String value) {
    return value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
  }
}
