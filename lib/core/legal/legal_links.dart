import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Los documentos legales viven en la Landing Page: así hay una sola versión publicada.
const _landingLegalBase =
    'https://upc-pre-202620-1acc0238-4950-cognitech.github.io/mindflow-landingPage/assets/legal';
const termsUrl = '$_landingLegalBase/terms.html';
const privacyUrl = '$_landingLegalBase/privacy.html';

Future<void> openLegalDocument(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text('No se pudo abrir el enlace: $url')));
  }
}
