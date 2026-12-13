import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';

class PaymentsBuilder extends StatefulWidget {
  const PaymentsBuilder({
    super.key,
    required this.galaId,
    required this.builder,
  });
  final String galaId;
  final Widget Function(BuildContext context, List<Payment> payments) builder;

  @override
  State<PaymentsBuilder> createState() => _PaymentsBuilderState();
}

class _PaymentsBuilderState extends State<PaymentsBuilder> {
  StreamSubscription<List<Payment>>? sub;
  List<Payment> payments = const [];

  @override
  void initState() {
    super.initState();
    listen();
  }

  @override
  void didUpdateWidget(PaymentsBuilder old) {
    super.didUpdateWidget(old);
    if (old.galaId != widget.galaId) {
      payments = const [];
      listen();
    }
  }

  void listen() {
    sub?.cancel();
    sub = Cloud.instance.payments(widget.galaId).listen((list) {
      if (mounted) setState(() => payments = list);
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, payments);
}
