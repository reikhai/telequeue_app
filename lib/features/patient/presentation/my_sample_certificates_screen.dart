import 'package:flutter/material.dart';

import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/sample_label.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/pdf_files.dart';
import '../../../services/sample_mc_service.dart';

/// The patient's own sample certificates.
class MySampleCertificatesScreen extends StatefulWidget {
  const MySampleCertificatesScreen({
    super.key,
    required this.uid,
    required this.sampleMc,
  });
  final String uid;
  final SampleMcService sampleMc;

  @override
  State<MySampleCertificatesScreen> createState() =>
      _MySampleCertificatesScreenState();
}

class _MySampleCertificatesScreenState
    extends State<MySampleCertificatesScreen> {
  late final _certificates = widget.sampleMc.myCertificates(widget.uid);

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'My Sample Certificates',
    children: [
      LiveBuilder<List<SampleMc>>(
        what: 'certificates',
        stream: _certificates,
        isEmpty: (certificates) => certificates.isEmpty,
        builder: (context, live) => Column(
          children: [
            if (!live.isLive)
              const FeedbackBanner(
                'Connection interrupted. Reconnecting...',
                kind: FeedbackKind.warning,
              ),
            if (live.value.isEmpty)
              const PageIntro(
                picture: IconBadge(Icons.description_outlined, size: 96),
                title: 'No sample certificates available yet.',
              )
            else
              const SampleLabel(),
            for (final certificate in live.value)
              _CertificateCard(
                key: ValueKey(certificate.entryId),
                certificate: certificate,
                sampleMc: widget.sampleMc,
                isLive: live.isLive,
              ),
          ],
        ),
      ),
    ],
  );
}

class _CertificateCard extends StatefulWidget {
  const _CertificateCard({
    super.key,
    required this.certificate,
    required this.sampleMc,
    required this.isLive,
  });
  final SampleMc certificate;
  final SampleMcService sampleMc;
  final bool isLive;

  @override
  State<_CertificateCard> createState() => _CertificateCardState();
}

class _CertificateCardState extends State<_CertificateCard> with QueueActions {
  Future<void> _view() => run(() async {
    final file = await widget.sampleMc.download(widget.certificate.entryId);
    await PdfFiles.view(file.name, file.bytes);
  });

  Future<void> _download() async {
    var isSaved = false;
    await run(() async {
      final file = await widget.sampleMc.download(widget.certificate.entryId);
      isSaved = await PdfFiles.save(file.name, file.bytes);
    });
    if (!isSaved || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('PDF saved.')));
  }

  @override
  Widget build(BuildContext context) {
    final certificate = widget.certificate;
    final small = Theme.of(context).textTheme.bodySmall;
    final date = MaterialLocalizations.of(context).formatMediumDate;
    final canOpen = widget.isLive && !busy;
    return TeleQueueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBadge(Icons.description_outlined, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      certificate.certificateId,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text('Issued ${date(certificate.issuedAt)}', style: small),
                    Text('Consultation ${certificate.entryId}', style: small),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canOpen ? _view : null,
            child: BusyLabel('View PDF', busy: busy),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: canOpen ? _download : null,
            child: const Text('Download PDF'),
          ),
          ...errorNotice,
        ],
      ),
    );
  }
}
