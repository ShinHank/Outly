import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../core/route_planner.dart';

Future<void> openPlacePage(
  BuildContext context, {
  required ApiService api,
  required String name,
  required double latitude,
  required double longitude,
  String website = '',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  Uri? uri;
  if (website.isNotEmpty) {
    uri = Uri.tryParse(website);
  } else {
    final city = (latitude == 0 && longitude == 0)
        ? ''
        : await api.cityOf(latitude, longitude);
    uri = Uri.https('www.google.com', '/search', {
      'q': [name, city].where((part) => part.isNotEmpty).join(' '),
    });
  }
  if (uri == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Invalid web address.')),
    );
    return;
  }
  try {
    var opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!opened) {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the page.')),
      );
    }
  } catch (e) {
    debugPrint('[Outly] could not open $uri: $e');
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open the page.')),
    );
  }
}

/// Asks before leaving the app, instead of redirecting straight to the web.
Future<void> confirmOpenPlacePage(
  BuildContext context, {
  required ApiService api,
  required String name,
  required double latitude,
  required double longitude,
  String website = '',
}) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.public_rounded),
      title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: Text(
        website.isNotEmpty
            ? 'This opens the shop\'s website in your browser.'
            : 'This searches the web for this place in your browser.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Open'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  await openPlacePage(
    context,
    api: api,
    name: name,
    latitude: latitude,
    longitude: longitude,
    website: website,
  );
}
