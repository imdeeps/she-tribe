import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/directions_link.dart';
import '../widgets/common.dart';
import 'pay_screen.dart';
import 'ticket_screen.dart';

class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PageScroll(
      title: 'Events',
      subtitle: 'Small, beautifully hosted and highly interactive.',
      onRefresh: app.refresh,
      children: [
        if (app.events.isEmpty)
          SoftCard(
            child: Text('No events are open right now. Our next one will appear here.',
                style: Brand.body(16, height: 1.5)),
          ),
        for (final e in app.events)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _EventCard(event: e, reg: app.registrationFor(e.id)),
          ),
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.reg});

  final TribeEvent event;
  final Registration? reg;

  @override
  Widget build(BuildContext context) {
    final lowest = event.tiers.isEmpty ? null : event.tiers.first.priceInr;
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => EventDetailScreen(eventId: event.id)),
      ),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (reg?.isPaid ?? false) const Tag('You\u2019re registered'),
            if (reg != null && !reg!.isPaid) const Tag('Payment pending'),
            if (reg != null) const SizedBox(height: 10),
            Text(event.title, style: Brand.display(26, weight: FontWeight.w700, height: 1.15)),
            const SizedBox(height: 8),
            Text(formatDate(event.startsAt),
                style: Brand.body(15, weight: FontWeight.w600, color: Brand.ink)),
            if (event.venue.isNotEmpty) Text(event.venue, style: Brand.body(15)),
            DirectionsLink(venue: event.venue, mapsUrl: event.mapsUrl),
            const SizedBox(height: 10),
            Text(
              lowest == null ? 'Tickets coming soon' : 'Tickets ${formatInr(lowest)}',
              style: Brand.body(15, weight: FontWeight.w700, color: Brand.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.eventId});

  final String eventId;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  bool _busy = false;

  void _openPay(String paymentId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PayScreen(paymentId: paymentId)),
    );
  }

  Future<void> _reserve(AppState app, TicketTier tier) async {
    setState(() => _busy = true);
    try {
      final pay = await app.requestTicketPayment(widget.eventId, tier.id);
      if (!mounted) return;
      if (pay.status == 'approved') {
        snack(context, 'You\u2019re registered!');
      } else {
        _openPay(pay.id);
      }
    } catch (e) {
      if (mounted) snack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    TribeEvent? event;
    for (final e in app.events) {
      if (e.id == widget.eventId) event = e;
    }
    final reg = app.registrationFor(widget.eventId);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Brand.cream,
        foregroundColor: Brand.ink,
        title: const Text('Event'),
      ),
      body: event == null
          ? const Center(child: Text('This event is no longer available.'))
          : RefreshIndicator(
              onRefresh: app.refresh,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    children: _content(app, event, reg),
                  ),
                ),
              ),
            ),
    );
  }

  List<Widget> _content(AppState app, TribeEvent event, Registration? reg) {
    return [
      Text(event.title, style: Brand.display(34, weight: FontWeight.w700, height: 1.1)),
      if (event.subtitle.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(event.subtitle, style: Brand.body(17, height: 1.5)),
        ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (event.hasEnded) const Tag('Event ended'),
          Tag(formatDate(event.startsAt)),
          if (event.venue.isNotEmpty) Tag(event.venue),
          if (event.capacity != null && !event.hasEnded)
            Tag(app.seatsLabel(event) ?? '${event.capacity} seats'),
        ],
      ),
      DirectionsLink(venue: event.venue, mapsUrl: event.mapsUrl),
      if (reg?.isPaid ?? false) ...[
        const SizedBox(height: 20),
        SoftCard(
          color: Brand.plum,
          borderColor: Brand.plum,
          child: Row(
            children: [
              const Icon(Icons.confirmation_number, color: Brand.coral, size: 32),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You\u2019re in!',
                        style: Brand.display(22, color: Brand.cream, weight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('${app.profile?.fullName ?? ''} \u00B7 ${formatInr(reg!.amountInr)} paid',
                        style: Brand.body(15, color: const Color(0xFFF3DFE0))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 24),
      Text('Tickets', style: Brand.display(24)),
      if (reg != null && app.lastPaymentRejected(reg.id) && app.openPaymentForRegistration(reg.id) == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Your last payment could not be confirmed. You can try again, or message us with your transaction ID.',
            style: Brand.body(14, color: const Color(0xFFB3123F), weight: FontWeight.w600, height: 1.4),
          ),
        ),
      const SizedBox(height: 12),
      if (event.tiers.isEmpty)
        Text('Tickets coming soon.', style: Brand.body(16))
      else
        ResponsiveWrap(
          minItemWidth: 250,
          children: [
            // Early Bird is retired and replaced by Tribe Brew.
            if (app.plans.any((p) => p.code == 'cafe')) _brewCard(app, event, reg),
            for (final t in event.tiers)
              if (t.name != 'Early Bird' && t.name != 'Tribe Brew') _tierCard(app, event, t, reg),
          ],
        ),
      if (event.description.isNotEmpty) ...[
        const SizedBox(height: 28),
        Text(event.description, style: Brand.body(17, height: 1.6)),
      ],
      if (event.highlights.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('What to expect', style: Brand.display(24)),
        const SizedBox(height: 12),
        for (var i = 0; i < event.highlights.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  child: Text('${i + 1}.', style: Brand.body(17, weight: FontWeight.w700, height: 1.5)),
                ),
                Expanded(child: Text(event.highlights[i], style: Brand.body(17, height: 1.5))),
              ],
            ),
          ),
      ],
    ];
  }

  Future<void> _joinBrew(AppState app, Plan plan) async {
    setState(() => _busy = true);
    try {
      final pay = await app.requestMembershipPayment(plan.code);
      if (!mounted) return;
      _openPay(pay.id);
    } catch (e) {
      if (mounted) snack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _brewCard(AppState app, TribeEvent event, Registration? reg) {
    Plan? plan;
    for (final p in app.plans) {
      if (p.code == 'cafe') plan = p;
    }
    if (plan == null) return const SizedBox.shrink();
    final isCurrent = app.isMember && app.membership?.planCode == plan.code;
    final open = app.openMembershipPayment(plan.code);
    final hasSeat = reg != null && reg.status == 'paid';
    final soldOut = app.seatsLeft(event) == 0 && !hasSeat;
    final Widget action;
    if (open != null) {
      action = FilledButton(
        onPressed: () => _openPay(open.id),
        child: Text(open.status == 'submitted' ? 'Awaiting confirmation' : 'Complete payment'),
      );
    } else if (event.hasEnded && !hasSeat) {
      action = const FilledButton(onPressed: null, child: Text('Event ended'));
    } else if (soldOut) {
      action = const FilledButton(onPressed: null, child: Text('Sold out'));
    } else {
      final pl = plan;
      action = FilledButton(
        onPressed: _busy ? null : () => _joinBrew(app, pl),
        child: Text(_busy ? 'Please wait...' : (isCurrent ? 'Renew Tribe Brew' : 'Join Tribe Brew')),
      );
    }
    return SoftCard(
      borderColor: isCurrent ? Brand.accent : Brand.cardLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(plan.name, style: Brand.display(22, weight: FontWeight.w700)),
          if (plan.tagline.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(plan.tagline, style: Brand.body(14, height: 1.4)),
          ],
          const SizedBox(height: 6),
          Text(formatInr(plan.priceInr),
              style: Brand.display(30, weight: FontWeight.w700, color: Brand.accent)),
          const SizedBox(height: 6),
          for (final p in plan.perks) PerkRow(p),
          if (app.seatsLabel(event) != null) ...[
            const SizedBox(height: 4),
            Text(app.seatsLabel(event)!,
                style: Brand.body(15, weight: FontWeight.w700, color: Brand.accent)),
          ],
          const SizedBox(height: 18),
          if (hasSeat) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => TicketScreen(eventId: event.id)),
                ),
                child: const Text('View your event ticket'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: action),
          ] else
            SizedBox(width: double.infinity, child: action),
        ],
      ),
    );
  }

  Widget _tierCard(AppState app, TribeEvent event, TicketTier t, Registration? reg) {
    final memberPrice = (app.isMember && t.memberPriceInr != null) ? t.memberPriceInr! : null;
    final price = memberPrice ?? t.priceInr;
    final mine = reg != null && reg.tierId == t.id;
    final paid = reg?.isPaid ?? false;

    final open = (mine && reg != null) ? app.openPaymentForRegistration(reg.id) : null;
    Widget action;
    if (paid) {
      action = FilledButton(
        onPressed: mine
            ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => TicketScreen(eventId: event.id)),
                )
            : null,
        child: Text(mine ? 'View your ticket' : 'Reserve Seat'),
      );
    } else if (open != null) {
      action = FilledButton(
        onPressed: () => _openPay(open.id),
        child: Text(open.status == 'submitted' ? 'Awaiting confirmation' : 'Complete payment'),
      );
    } else if (event.hasEnded) {
      action = const FilledButton(onPressed: null, child: Text('Event ended'));
    } else if (app.seatsLeft(event) == 0) {
      action = const FilledButton(onPressed: null, child: Text('Sold out'));
    } else {
      action = FilledButton(
        onPressed: _busy ? null : () => _reserve(app, t),
        child: Text(_busy
            ? 'Please wait...'
            : (price == 0 ? 'Reserve (free)' : 'Reserve ${formatInr(price)}')),
      );
    }

    return SoftCard(
      borderColor: mine ? Brand.accent : Brand.cardLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.name, style: Brand.display(22, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatInr(price), style: Brand.display(30, weight: FontWeight.w700, color: Brand.accent)),
              if (memberPrice != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 4),
                  child: Text('member price', style: Brand.body(13, weight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (t.name == 'Premium')
            // The perks stay a surprise until you are inside.
            ExcludeSemantics(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final p in t.perks) PerkRow(p)],
                  ),
                ),
              ),
            )
          else
            for (final p in t.perks) PerkRow(p),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: action),
        ],
      ),
    );
  }
}
