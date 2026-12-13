# VitalTable admin console

A private Flutter web app for running VitalTable. It holds no secrets: it
talks to Supabase Auth and to one server function, `admin-api`, which checks
role and two-step sign-in on every call.

Design: `docs/superpowers/specs/2026-11-23-admin-console-design.md`. Look and
copy: `design/vitaltable-admin-mockup.html`. Contract (actions and types):
`docs/superpowers/plans/2026-11-23-admin-console.md`, "Shared contract".

## Run it

```sh
flutter pub get
flutter analyze
flutter test

# With the in-memory demo backend: no server, no network.
flutter run -d chrome --dart-define=FAKE_API=true
flutter build web --release --dart-define=FAKE_API=true

# Against the real project (needs admin-api deployed).
flutter build web --release
```

The build is static files in `build/web`. The app uses plain paths
(`/users`, not `#/users`), so the host must answer every page address with
`index.html`. `web/vercel.json` does that on Vercel and is copied into
`build/web` by the build, so deploy `build/web` as it is. It:

- rewrites any path that does not end in a file extension to `/index.html`
  (real files, and missing files, are left alone);
- sends `frame-ancestors 'none'` and `X-Frame-Options: DENY`,
  `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`,
  `X-Robots-Tag: noindex, nofollow`, HSTS and a closed `Permissions-Policy`
  on everything;
- sends `Cache-Control: no-store` for the page and `no-cache` for the app's
  code (Flutter's file names are not versioned, so they must be checked on
  every load).

On another host, reproduce those three things.

The Supabase project's allowed redirect addresses must include
`<origin>/set-password` and `<origin>/welcome`, and `admin-api` needs
`ADMIN_CONSOLE_URL` set to the origin.

### The demo backend (`FAKE_API=true`)

`lib/data/fake/` holds a fake sign-in (`FakeAuthGateway`) and a fake server
(`DemoBackend`, served through `FakeAdminApi`) with example.com data for
every page and every action in the contract. Nothing is saved; a reload
starts again.

Any email and password signs in; any 6 digits pass two-step.

| To see | Do this |
|---|---|
| Owner | sign in with any email, for example `maya@example.com` |
| Admin | an email starting `dana.` or `admin` |
| Viewer | an email starting `priya.` or `viewer` |
| First-time set-up (QR, recovery codes) | an email starting `sam.` or `new.` |
| "You don't have access" | an email starting `jo.` |
| Sign-in problems | password `wrong`, `locked` or `offline` |
| Code problems | code `000000` (wrong) or `111111` (too many tries) |
| A used recovery code | a recovery code containing `used` |
| Invite link landing | open `/welcome` |
| Reset link landing | open `/set-password` |
| Dead link | open `/link-expired` |
| Wrong current password (My account) | current password `wrong` |
| A rejected or untestable API key | a key containing `bad` or `offline` |

The demo enforces the same gate as the real function, so a Viewer's writes
fail with `forbidden` and nothing but `me.get`, `me.setup.complete` and
`me.recovery.use` answers before two-step.

Model names in the demo's AI providers match the server's `pricing.ts`. The
real list comes from the server.

## Layout of the code

```
lib/app/         config, router (redirect rules), shell wiring, idle sign-out
lib/data/        AdminApi, models, session (AuthGateway + SessionController),
                 providers, Supabase implementation, fake/ (demo backend)
lib/components/  the console's desktop components (catalogue below)
lib/features/    one folder per page; auth/ holds the signed-out screens
lib/platform/    the few direct browser calls (storage, file download)
test/            mirrors lib/; helpers/pump.dart runs the console on fakes
```

Pages for Overview, Analytics, Plan health, Users, AI provider, App
settings, Admins and Activity log are placeholders
(`lib/features/<page>/<page>_page.dart`, plus `users/user_detail_page.dart`):
each renders `AcPage` with the mockup's title and lead and a loading state.
A later task replaces only its own file.

## Routes

Signed out or part-way through sign-in: `/sign-in`, `/code`, `/recovery`,
`/forgot`, `/forgot/sent`, `/set-password`, `/welcome`, `/link-expired`,
`/setup`, `/setup/codes`, `/no-access`.

In the console: `/overview`, `/analytics`, `/health`, `/users`,
`/users/:id`, `/provider`, `/settings`, `/admins`, `/activity`, `/account`.
Any other address shows "page not found" inside the console.

Constants are in `Routes` (`lib/app/router.dart`). The redirect is the pure
function `redirectFor(Gate, path)` in the same file; its doc comment lists
the rules in order and `test/app/redirect_test.dart` covers the matrix. The
page a signed-out person asked for, or was on when signed out for being
idle, is remembered and restored after sign-in.

## What later pages build on

### Providers (`lib/data/providers.dart`)

| Provider | Type | Use |
|---|---|---|
| `adminApiProvider` | `AdminApi` | every server call |
| `meProvider` | `AsyncValue<Me>` | the signed-in admin |
| `canWriteProvider` | `bool` | false for a Viewer: render no enabled write control |
| `isOwnerProvider` | `bool` | owner-only controls |
| `sessionProvider` | `SessionController` | sign-out, `reloadMe()`, `setMe(me)` |
| `navAttentionProvider` | `Map<String, String>` | navigation dots: route to `'warn'` or `'bad'` |
| `leaveGuardProvider` | `LeaveGuard?` | asked before navigating away or signing out |
| `idleTimeoutProvider` | `Duration` | 30 minutes; override in tests |
| `themeModeProvider` | `ThemeMode` | light or dark, saved in the browser |
| `authGatewayProvider` | `AuthGateway` | sign-in and authenticator calls |

### Calling the server

```dart
final api = ref.read(adminApiProvider);
try {
  final user = UserDetail.fromJson(await api.call<Json>('users.get', {'id': id}));
  final rows = listOf(await api.call<List<Object?>>('admins.list'), AdminRow.fromJson);
  final page = Page.fromJson(
    await api.call<Json>('users.list', {'filter': 'all', 'page': 1}),
    UserRow.fromJson,
  );
} on ApiFailure catch (e) {
  // e.code is a contract code, or 'offline' when the request never arrived.
  // e.details carries e.g. SettingConflict.of(e) for a settings conflict.
}
```

`lib/data/models.dart` has one immutable class per contract type, each with
`fromJson`. The contract's `Provider` type is `AiProvider` in Dart, so it
does not collide with Riverpod's `Provider`. Helpers: `listOf`, `objectOf`,
`codesOf`, `SettingConflict.of`.

### Unsaved changes (App settings)

```dart
ref.read(leaveGuardProvider.notifier).state = (context, reason) async {
  // reason is LeaveReason.navigate or LeaveReason.signOut.
  return await confirmDiscard(context, reason); // false keeps the person here
};
// Clear it when there is nothing to lose and in dispose:
ref.read(leaveGuardProvider.notifier).state = null;
```

The router asks the guard whenever a console page is left, however that
happens: a navigation click, a link on the page, or the browser's Back and
Forward buttons (if the person stays, the address is put back). The sign-out
button asks it with `LeaveReason.signOut`. Closing or reloading the tab is
the browser's own question; the settings page turns that on through
`unloadGuardProvider` while there are unsaved changes.

### Navigation dots

```dart
ref.read(navAttentionProvider.notifier).state = {
  '/health': 'bad',      // red dot, read out as "has a problem"
  '/provider': 'warn',   // amber dot, read out as "needs attention"
};
```

## Testing with fakes

`test/helpers/pump.dart`:

```dart
// The whole console on the demo backend, signed in as the Owner.
final c = await pumpConsole(tester,
    auth: signedInAs('maya@example.com'), at: '/users');
expect(c.path, '/users');

// Replace some answers; everything else still comes from DemoBackend.
final c = await pumpConsole(tester,
    auth: signedInAs('priya.nair@example.com'),      // a Viewer
    handlers: {
      'users.list': (p) => {'rows': [], 'total': 0, 'page': 1, 'page_size': 8},
      'users.grant': (p) => throw const ApiFailure('forbidden', 'No.'),
    });
expect(c.api.count('users.list'), 1);
expect(c.api.calls.last.params, {'filter': 'all', 'page': 1});

// One widget, themed, with the providers in place.
await pumpAc(tester, const MyPanel(), size: const Size(375, 800));

// Helpers.
await type(tester, 'Email address', 'a@example.com');   // an AcTextField by label
await tap(tester, button('Save name'));                   // an AcButton by label
expect(enabled(tester, 'Give free plans'), isFalse);
await settle(tester);   // use instead of pumpAndSettle (loading states never settle)
```

`FakeAdminApi(Map<String, FakeHandler>)`: a handler takes the params and
returns the response's `data`, or throws `ApiFailure`. Handlers can be
changed mid-test through `api.handlers`. `api.hold = completer.future` makes
every call wait, for loading states. Answers pass through JSON, as real
ones do. An action with no handler fails with code `server`.

`FakeAuthGateway` takes its state in the constructor (`signedIn`, `email`,
`hasFactor`, `aal2`, `link`), records `calls`, and `failNext =
AuthFailureKind.offline` makes the next call fail.

## Component catalogue

All in `lib/components/` and exported by `components.dart`. They use the
`vt_design` tokens (`context.vt`, `VtText`, `VtSpace`, `VtRadius`), work in
light and dark, and follow the mockup's breakpoints (`AcBreakpoints`:
`stack` 720, `drawer` 1024, `gateSplit` 900). Each class has a doc comment
with the same examples.

### AcPage

```dart
AcPage({required String title, String? lead, List<Widget> actions = const [],
        required Widget child, Widget? saveBar, Widget? back,
        bool hideTitle = false})
```

The scrolling page inside the shell: title, lead, header actions, then
`child`. Shows the view-only banner to a Viewer, keeps content to 1180 wide
with the mockup's gutters, sets the browser tab title, and pins `saveBar` to
the bottom when given.

```dart
AcPage(
  title: 'Users',
  lead: 'Look someone up by email…',
  actions: [AcSegmented(...)],
  child: async.when(
    loading: () => const AcPageState.loading(),
    error: (e, _) => AcPageState.error(onRetry: reload),
    data: (page) => page.rows.isEmpty
        ? const AcPageState.empty(title: 'No users yet', text: '…')
        : UsersTable(page),
  ),
)
```

### AcPageState

```dart
const AcPageState.loading()
const AcPageState.error({required VoidCallback? onRetry, String? text})
const AcPageState.empty({required String title, String? text, IconData? icon, Widget? action})
```

- loading: the mockup's skeleton (stat cells and a panel of shimmer bars),
  announced as "Loading".
- error: a panel with "We couldn't load this page", the mockup's
  reassurance text and a "Try again" button; announced.
- empty: a panel with a round mark, title, text and optional action.

`AcStateBlock` is the same centred block without the panel.

### AcPanel

```dart
AcPanel({String? title, String? lead, Widget? trailing, required Widget child,
         bool flush = false, Widget? footer})
```

The white card. `flush: true` removes the inner padding so a table runs edge
to edge; the title row and footer keep theirs.

### AcDataTable

```dart
AcDataTable({required List<AcColumn> columns, required List<AcTableRow> rows,
             bool? forceStacked})
AcColumn(String label, {int flex = 1, bool numeric = false, bool primary = false})
AcTableRow({required List<Widget> cells, VoidCallback? onTap,
            String? semanticLabel, Widget? detail})
```

Wide: a header row and one line per row; `numeric` columns align right; a
row with `onTap` is a button with a hover tint. At 720 and under it stacks
like the mockup: each row is a block, the `primary` cell first in bold, the
other cells on their own lines with the column name on the left. `detail`
shows full width under a row.

```dart
AcPanel(flush: true, child: AcDataTable(
  columns: const [AcColumn('Email', flex: 3, primary: true), AcColumn('Joined'),
                  AcColumn('Plans', numeric: true)],
  rows: [for (final u in users) AcTableRow(
    onTap: () => context.go('/users/${u.id}'),
    semanticLabel: 'Open ${u.email}',
    cells: [Text(u.email), Text(joined(u)), Text('${u.plans}')])],
))
```

### AcStatCell and AcLedger

```dart
AcStatCell({required String label, required String value, Widget? sub, VoidCallback? onTap})
AcLedger({required List<Widget> children, int columns = 3})
```

A key number: muted label, large figure, a line beneath. With `onTap` the
cell is a button. `AcLedger` is the bordered grid with hairlines: `columns`
across, 2 across at 720 and under.

### AcBarChart

```dart
AcBarChart({required List<AcBar> bars, required String summary,
            String suffix = '', bool error = false})
AcBar({required double value, required String label, String? tip})
AcBarChart.niceMax(double largest)   // 1, 2, 4, 5 or 8 times a power of ten
```

Bars with a y axis (top, middle, zero), the first and last x labels, and a
readout line that shows `summary` and switches to a bar's `tip` on hover.
One described image to a screen reader. `error: true` draws in the error
colour (failure rates); `suffix: '%'` labels the axis.

### AcMeter

```dart
AcMeter({required double value, required String label, AcTone tone = AcTone.ok,
         double? mark = 0.8, double height = 12})
```

A horizontal meter, 0 to 1, with a tick at `mark` (null for none). Tones:
`ok` green, `warn` amber, `bad` red.

### AcSegmented

```dart
AcSegmented<T>({required String label, required List<(T, String)> options,
                required T value, required ValueChanged<T>? onChanged})
```

Mutually exclusive choices in a sunken track; the chosen one is tinted.
`label` names the group for a screen reader.

### AcPill

```dart
AcPill(String text, {AcTone tone = AcTone.neutral, IconData? icon})
```

Tones: `neutral`, `ok`, `warn`, `bad`, `pro`.

### showAcDialog

```dart
Future<T?> showAcDialog<T>(BuildContext context, {
  required String title,
  required Widget Function(BuildContext, AcDialogHandle) builder,
  required String okLabel,
  required Future<T?> Function(AcDialogHandle) onOk,
  String cancelLabel = 'Cancel', bool danger = false, bool showCancel = true,
  bool okEnabled = true, String failureMessage = "We couldn't save that.",
})
```

What `onOk` does decides what happens:

- returns a value: the dialog closes with it;
- returns null: stays open (call `dialog.setError('…')` first, for
  validation);
- throws `AcDialogError(message, {retry})`: the message shows in the dialog;
- throws anything else: shows `failureText(error, failureMessage)` and
  keeps what the person typed. See "When a request fails" below for the
  wording and for when the button is "Try again" and when it is "Reload"
  (pass `onReload` so the page can refresh what it shows).

While `onOk` runs the confirm button shows a spinner. `dialog.okEnabled =
bool` gates the confirm button (typed confirmations, "I've saved these
codes"); `dialog.submit()` presses it (wire to `onSubmitted`). See
`lib/features/account/account_page.dart` for five real uses.

`showAcSnack(message, {actionLabel, onAction})` shows the snackbar from
anywhere.

### AcSaveBar

```dart
AcSaveBar({required String message, String? error, required VoidCallback? onDiscard,
           required VoidCallback? onSave, String saveLabel = 'Review and save',
           String discardLabel = 'Discard', bool saving = false})
```

Pass to `AcPage.saveBar` while there are unsaved changes.

### AcNavShell

```dart
AcNavShell({required String location, required List<AcNavGroup> groups,
            required String userName, required String roleLabel,
            required ValueChanged<String> onNavigate,
            required VoidCallback onToggleTheme, required VoidCallback onSignOut,
            required Widget child, Map<String, String> attention = const {},
            String accountRoute = '/account', bool darkShowing = false,
            bool focusPageOnOpen = false})
```

The frame: grouped side navigation with attention dots, the account block
(opens My account), light/dark switch and sign out. A drawer below 1024. A
"Skip to content" link is the first Tab stop. Pages do not use it directly:
the router wraps every console page in `ConsoleShell` (`lib/app/shell.dart`),
which feeds it from the providers.

### Controls

```dart
AcButton({required String label, VoidCallback? onPressed,
          AcButtonKind kind = AcButtonKind.primary, IconData? icon,
          bool loading = false, bool small = false, bool expand = false,
          String? disabledReason})
// kinds: primary, secondary, text, danger, dangerOutline, dangerText
AcLink(String label, {VoidCallback? onPressed, bool small = false})
AcIconButton({required IconData icon, required String label, VoidCallback? onPressed})
AcTextField({required String label, controller, hint, error, invalid, placeholder,
             obscure, enabled, maxLength, maxLines, keyboardType, autofillHints,
             focusNode, onChanged, onSubmitted, autofocus, inputFormatters})
AcCodeField({required String label, required TextEditingController controller,
             error, focusNode, onCompleted, onSubmitted, autofocus, showLabel})
AcCheckbox({required String label, required bool value, required ValueChanged<bool>? onChanged})
AcBanner(String text, {AcBannerKind kind = AcBannerKind.info, IconData? icon,
         String? lead, Widget? action})
AcErrorText(String text)
acFocus(FocusNode? node)   // use in place of node.requestFocus()
```

`acFocus` exists because a browser has two kinds of focus. After a click on
a button the page's focus is on the button while Flutter may still think a
field has it; a plain `requestFocus()` then does nothing and typing goes
nowhere. For the same reason fields take `autofocus: true` on `AcTextField`
and `AcCodeField` (which waits until the screen has drawn) and never
`TextField.autofocus`. Dialogs close on Escape whenever Cancel is offered.

For a Viewer, render write controls disabled with a reason:

```dart
AcButton(label: 'Give free plans',
  onPressed: ref.watch(canWriteProvider) ? grant : null,
  disabledReason: 'You have view-only access')
```

## Sign-in, in brief

- `AuthGateway` (`lib/data/session.dart`) is the interface;
  `SupabaseAuthGateway` implements it on Supabase Auth and its TOTP support
  (`auth.mfa.enroll / challengeAndVerify / unenroll`, assurance level from
  the session). The implicit flow is used because server-made invite links
  cannot carry a PKCE challenge and a reset link must work in any browser.
- Recovery codes and the admin record go through `admin-api`
  (`me.get`, `me.setup.complete`, `me.recovery.use`,
  `me.recovery.regenerate`, `me.update`, `me.leave`).
- Using a recovery code removes the authenticator; Supabase then ends every
  session, so the person is sent to sign-in with a notice and, after the
  password, lands in set-up. No new recovery codes are issued then.
- The server answers `mfa_required` whenever the admin's `two_step_on` is
  false, even on a session that passed two-step earlier (after a reset or a
  recovery code). The router sends such a person to set-up. A page that
  gets `mfa_required` or `unauthenticated` from a call should run
  `ref.read(sessionProvider).recheck(failure)`. For `mfa_required` it
  re-reads the session and the admin record so the router can move them.
- `admin-api` answers `unauthenticated` once the two-step sign-in is more
  than 12 hours old. `recheck(failure)` then ends the session in this
  browser: the person lands on sign-in with a notice and returns to the
  same page after signing in. It does not refresh and try again, which
  would only be refused again.
- A reset for someone with two-step asks for a code before the password is
  saved (Supabase requires it), then signs out everywhere.
- "Change password" checks the current password against the token endpoint
  directly, so this browser's session keeps its two-step level.
- Idle sign-out: 30 minutes without pointer or keyboard activity
  (`lib/app/idle.dart`). The time of the last activity is kept in the
  browser's `localStorage` (written at most every 15 seconds), so it is
  shared by every open tab of the console and outlives them: a tab left in
  the background does not sign out one that is in use, and reopening the
  console after more than 30 minutes drops the kept session before
  anything reads it. If the browser blocks storage, each tab uses its own
  clock and a kept session is never restored.
- Do not set a session time limit or inactivity timeout in the Supabase
  project's Auth settings. They apply to the whole project, so they would
  sign out people using the phone app. The console's limits are its own:
  the idle timer above in the browser, and the 12-hour limit that
  `admin-api` enforces on the server.

## When a request fails

`failureText(error, what)` (`lib/data/failure_copy.dart`) turns a failure
into words; `showAcDialog` uses it for anything `onOk` throws. The rule:
never say "Nothing was changed" unless the request is known not to have
run.

| Failure | What is said | Dialog button |
|---|---|---|
| `ApiFailure.notSent()` (browser offline, nothing sent) | "`what` Nothing was changed. You're offline. Reconnect and try again." | Try again |
| `offline` (connection lost after sending) | "`what` We lost the connection to VitalTable, so we can't tell whether it went through. Reload to check before you try again." | Reload |
| `timeout` (30 s; 60 s for `providers.setKey` and `providers.test`) | "`what` VitalTable is taking too long to answer, so we can't tell whether it went through. …" | Reload |
| `server` | the server's own message | Try again, or Reload when `details.partial` |
| `rate_limited` | "`what` Too many tries. Wait a few minutes and try again." | Try again |
| anything else | "`what` Something went wrong. Try again." | Try again |

`failureNeedsReload(error)` is the test for the right-hand column. For a
read, pass `write: false` to `failureText` for wording without the "went
through" part. Validation refusals (`invalid`, `conflict`, `not_found`,
`forbidden`) are for the page to word itself, usually by throwing
`AcDialogError`.

## Content security policy

`web/index.html` sets, by meta tag:

```
default-src 'none';
script-src 'self' 'wasm-unsafe-eval';
style-src 'self' 'unsafe-inline';
img-src 'self' data: blob:;
font-src 'self' data:;
connect-src 'self' https://ivtfundakquepcdrrpza.supabase.co;
worker-src 'self' blob:;
manifest-src 'self';
base-uri 'self'; form-action 'none'; object-src 'none'
```

Why each allowance is there:

- `script-src 'wasm-unsafe-eval'`: Flutter draws with CanvasKit, a
  WebAssembly module. This permits compiling WebAssembly only; `eval` and
  inline scripts stay blocked.
- CanvasKit is loaded from this site (`web/flutter_bootstrap.js` sets
  `canvasKitBaseUrl: "canvaskit/"`). Flutter's default is Google's CDN,
  which would need `https://www.gstatic.com` in `script-src` and
  `connect-src`. Keep the bootstrap file if you want to keep `'self'`.
- `style-src 'unsafe-inline'`: the Flutter engine adds `<style>` elements
  and inline styles to its own host elements at start-up.
- `connect-src … supabase.co`: Auth and `admin-api`.
- No font host is allowed. Flutter web normally downloads Roboto from
  `fonts.gstatic.com` at every start; `pubspec.yaml` registers the bundled
  Figtree under the name Roboto so that request is never made. What this
  costs: a character the bundled fonts lack (Arabic, Chinese, emoji in a
  name, say) shows as an empty box, because Flutter fetches such fallback
  fonts from the same host. To allow that, add `https://fonts.gstatic.com`
  to `connect-src`; the console then contacts Google when such a character
  appears.
- `img-src data: blob:` and `worker-src blob:`: used by the engine for
  decoded images and its helpers; `blob:` is also how recovery codes are
  downloaded as a file.

`frame-ancestors` cannot be set by meta tag, so it is sent as a header,
with the other security headers, by `web/vercel.json` (see "Run it").

The page also carries `<meta name="robots" content="noindex,nofollow">` and
ships a `robots.txt` that disallows everything.
