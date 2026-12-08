import 'dart:async';

import 'package:flutter/foundation.dart';

import 'backend.dart';
import 'models.dart';
import 'config.dart';
import 'pixel/pixel.dart';

enum AppStage { loading, signedOut, needsProfile, ready }

class AppState extends ChangeNotifier {
  AppState(this.backend);

  final Backend backend;
  StreamSubscription<void>? _sub;
  bool _loading = false;

  AppStage stage = AppStage.loading;

  /// Name typed on the sign-in screen when she came from the pay link (?pay=1).
  /// Used once to create her profile so she goes straight to payment.
  String? quickJoinName;
  Profile? profile;
  List<TribeEvent> events = [];
  List<Registration> registrations = [];
  List<Plan> plans = [];
  Membership? membership;
  List<Post> posts = [];
  List<Profile> directory = [];
  Commitment commitment = const Commitment();
  PaymentSettings paymentSettings = const PaymentSettings(upiId: '');
  List<PaymentRequest> payments = [];
  List<AdminPayment> pending = [];
  List<AdminPayment> approvedTickets = [];
  bool isAdmin = false;
  String? phone;
  String? whatsapp;
  Map<String, int> seatsTakenByEvent = {};
  int tab = 0;
  String? error;

  /// Seats still open for an event, or null when the event has no limit.
  int? seatsLeft(TribeEvent e) {
    final cap = e.capacity;
    if (cap == null) return null;
    final left = cap - (seatsTakenByEvent[e.id] ?? 0);
    return left < 0 ? 0 : (left > cap ? cap : left);
  }

  /// Seat counts are no longer shown publicly; only "Sold out" appears, once every seat is taken.
  String? seatsLabel(TribeEvent e) => seatsLeft(e) == 0 ? 'Sold out' : null;

  bool get isMember => membership?.isActive ?? false;
  /// The member directory is only for the Annual plan, which is not open yet.
  bool get isAnnualMember => isMember && membership?.planCode == 'annual';

  Registration? registrationFor(String eventId) {
    for (final r in registrations) {
      if (r.eventId == eventId && r.status != 'cancelled') return r;
    }
    return null;
  }

  /// The payment still being worked on for a ticket, if any.
  PaymentRequest? openPaymentForRegistration(String registrationId) {
    for (final p in payments) {
      if (p.registrationId == registrationId && p.isOpen) return p;
    }
    return null;
  }

  /// True if the last payment attempt for this ticket was turned down.
  bool lastPaymentRejected(String registrationId) {
    for (final p in payments) {
      if (p.registrationId == registrationId) return p.status == 'rejected';
    }
    return false;
  }

  PaymentRequest? openMembershipPayment(String planCode) {
    for (final p in payments) {
      if (p.kind == 'membership' && p.planCode == planCode && p.isOpen) return p;
    }
    return null;
  }

  PaymentRequest? paymentById(String id) {
    for (final p in payments) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> init() async {
    _sub = backend.authChanges.listen((_) => load());
    await load();
  }

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    try {
      if (backend.userId == null) {
        stage = AppStage.signedOut;
      } else {
        Pixel.start();
        profile = await backend.myProfile();
        // Pay link (?pay=1): a first-time visitor typed her name on the sign-in screen,
        // so create her profile with it and skip the full profile form.
        final quick = quickJoinName?.trim() ?? '';
        if ((profile == null || !profile!.isComplete) && quick.isNotEmpty) {
          final id = backend.userId!;
          final p = Profile(id: id, fullName: quick);
          await backend.saveProfile(p);
          Pixel.track('CompleteRegistration', onceKey: 'registered');
          profile = p;
        }
        quickJoinName = null;
        if (profile == null || !profile!.isComplete) {
          stage = AppStage.needsProfile;
        } else {
          await _loadData();
          if (stage != AppStage.ready) _landOnMembership();
          stage = AppStage.ready;
        }
      }
      error = null;
    } catch (e) {
      error = _clean(e);
      if (stage == AppStage.loading) {
        stage = backend.userId == null ? AppStage.signedOut : AppStage.ready;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadData() async {
    final r = await Future.wait<Object?>([
      backend.events(),
      backend.myRegistrations(),
      backend.plans(),
      backend.myMembership(),
      backend.posts(),
      backend.directory(),
      backend.myCommitment(),
      backend.myPayments(),
      backend.paymentSettings(),
      backend.amIAdmin(),
      backend.myPhone(),
      backend.myWhatsapp(),
      // If the seat count cannot load, the rest of the app still works.
      backend.seatsTaken().catchError((Object _) => <String, int>{}),
    ]);
    events = r[0] as List<TribeEvent>;
    registrations = r[1] as List<Registration>;
    plans = r[2] as List<Plan>;
    membership = r[3] as Membership?;
    posts = r[4] as List<Post>;
    directory = r[5] as List<Profile>;
    commitment = r[6] as Commitment;
    payments = r[7] as List<PaymentRequest>;
    // Tell Meta about a member's own approved payments, once each (from the
    // member's browser, so it is attributed to the right person).
    for (final p in payments) {
      if (p.status == 'approved' && p.createdAt.isAfter(DateTime.utc(2026, 11, 6))) {
        Pixel.track('Purchase',
            params: {'value': p.amountInr, 'currency': 'INR', 'content_name': p.label},
            onceKey: 'purchase_${p.id}');
      }
    }
    paymentSettings = r[8] as PaymentSettings;
    isAdmin = r[9] as bool;
    phone = r[10] as String?;
    whatsapp = r[11] as String?;
    seatsTakenByEvent = r[12] as Map<String, int>;
    pending = isAdmin ? await backend.pendingPayments() : <AdminPayment>[];
    approvedTickets = isAdmin ? await backend.recentApprovedTickets() : <AdminPayment>[];
  }

  /// Pull-to-refresh and when returning from the payment page.
  Future<void> refresh() async {
    if (stage != AppStage.ready) return;
    try {
      await _loadData();
      error = null;
    } catch (e) {
      error = _clean(e);
    }
    notifyListeners();
  }

  /// The full payment history for the admin page. Loaded when that page opens.
  Future<List<AdminPayment>> loadAllPayments() => backend.allPayments();

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  Future<void> saveWhatsapp(String mobile) async {
    await backend.saveWhatsapp('+91$mobile');
    whatsapp = '+91$mobile';
    notifyListeners();
  }

  Future<void> sendCode(String phone) => backend.sendCode(phone);

  Future<void> verifyCode(String phone, String code) async {
    await backend.verifyCode(phone, code);
    await load();
  }

  Future<void> signInDemo() async {
    await backend.signInDemo();
    await load();
  }

  Future<void> saveProfile(Profile p) async {
    final firstTime = !(profile?.isComplete ?? false);
    await backend.saveProfile(p);
    if (firstTime) Pixel.track('CompleteRegistration', onceKey: 'registered');
    profile = p;
    await _loadData();
    _landOnMembership();
    stage = AppStage.ready;
    notifyListeners();
  }

  Future<void> signOut() async {
    await backend.signOut();
    _reset();
  }

  Future<void> deleteAccount() async {
    await backend.deleteAccount();
    _reset();
  }

  void _reset() {
    profile = null;
    events = [];
    registrations = [];
    membership = null;
    posts = [];
    directory = [];
    commitment = const Commitment();
    payments = [];
    pending = [];
    approvedTickets = [];
    isAdmin = false;
    phone = null;
    whatsapp = null;
    tab = 0;
    stage = AppStage.signedOut;
    notifyListeners();
  }

  /// Members land on the Membership page right after signing in (admins keep Home).
  /// While Membership is archived everyone lands on Home.
  void _landOnMembership() {
    tab = (isAdmin || !Config.showMembership) ? 0 : 3;
  }

  void _trackCheckout(PaymentRequest p) => Pixel.track('InitiateCheckout',
      params: {'value': p.amountInr, 'currency': 'INR', 'content_name': p.label});

  Future<PaymentRequest> requestTicketPayment(String eventId, String tierId) async {
    final p = await backend.requestTicketPayment(eventId: eventId, tierId: tierId);
    _trackCheckout(p);
    await refresh();
    return p;
  }

  Future<PaymentRequest> requestMembershipPayment(String planCode) async {
    final p = await backend.requestMembershipPayment(planCode);
    _trackCheckout(p);
    await refresh();
    return p;
  }

  Future<void> submitPayment(String paymentId, String phone) async {
    await backend.submitPayment(paymentId: paymentId, phone: phone);
    await refresh();
  }

  Future<void> updatePaymentPhone(String paymentId, String phone) async {
    await backend.updatePaymentPhone(paymentId: paymentId, phone: phone);
    await refresh();
  }

  /// Sends the confirmation email again (admin only).
  Future<void> resendTicketEmail(String paymentId) async {
    await backend.sendTicketEmail(paymentId, resend: true);
    await refresh();
  }

  /// Returns a warning message if the approval worked but the confirmation
  /// email could not be sent, otherwise null.
  Future<String?> reviewPayment(String paymentId, bool approve, {bool email = false}) async {
    await backend.reviewPayment(paymentId: paymentId, approve: approve);
    String? warning;
    if (approve && email) {
      try {
        await backend.sendTicketEmail(paymentId);
      } catch (e) {
        warning = 'Approved, but the confirmation email was not sent: ${_clean(e)}';
      }
    }
    await refresh();
    return warning;
  }

  Future<void> addPost(String kind, String text) async {
    await backend.addPost(
      authorName: profile?.fullName ?? 'Member',
      kind: kind,
      text: text,
    );
    posts = await backend.posts();
    notifyListeners();
  }

  Future<void> setDirectoryOptIn(bool value) async {
    final p = profile;
    if (p == null) return;
    final updated = p.copyWith(directoryOptIn: value);
    await backend.saveProfile(updated);
    profile = updated;
    notifyListeners();
  }

  Future<void> saveCommitment(Commitment c) async {
    await backend.saveCommitment(c);
    commitment = c;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
