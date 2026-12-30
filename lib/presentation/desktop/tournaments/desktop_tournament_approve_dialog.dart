import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compact confirmation dialog allowing partial/full payment & method selection
/// (`cash` / `instapay` / `wallet`) when approving a pending player.
Future<void> showDesktopApprovePlayerDialog(
  BuildContext context,
  WidgetRef ref,
  TournamentDetailVm detail,
  TournamentPlayerRow player,
) async {
  final int maxDue = (detail.tournament.entryFeePiasters - player.paidPiasters)
      .clamp(0, detail.tournament.entryFeePiasters);
  final TextEditingController paidCtrl = TextEditingController(
    text: Money.fromPiasters(maxDue).formatEgp(withCurrency: false),
  );
  String method = 'cash';

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: Text('قبول وتأكيد: ${player.nickname}'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (maxDue > 0) ...<Widget>[
                TextField(
                  controller: paidCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'المبلغ المحصل الآن (الحد: ${Money.fromPiasters(maxDue).formatEgp()})',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'cash', child: Text('كاش')),
                    DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                    DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة')),
                  ],
                  onChanged: (String? v) {
                    if (v != null) setLocal(() => method = v);
                  },
                ),
              ] else
                const Text('البطولة مجانية أو تم السداد بالكامل.'),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              try {
                final int paid = maxDue == 0
                    ? 0
                    : Money.parseEgp(paidCtrl.text.trim().isEmpty ? '0' : paidCtrl.text.trim()).piasters;
                await ref.read(tournamentsProvider.notifier).approvePendingPlayer(
                  tournamentId: detail.tournament.id,
                  playerId: player.id,
                  paidPiasters: paid,
                  paymentMethod: method,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              } on Exception catch (e) {
                if (context.mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            child: const Text('تأكيد القبول'),
          ),
        ],
      ),
    ),
  );
  paidCtrl.dispose();
}
