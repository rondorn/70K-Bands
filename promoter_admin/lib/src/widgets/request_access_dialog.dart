import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/dropbox_access_request_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_folder_access_service.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/app_shell.dart';

export 'package:promoter_admin/src/services/dropbox_access_request_service.dart'
    show dropboxAccessRequestMessage;

Future<void> showRequestDropboxAccessDialog({
  required BuildContext context,
  required DropboxApi dropboxApi,
  required FestivalWorkspace workspace,
  String accountLabel = '',
}) async {
  var loading = true;
  String? error;
  var accountId = '';
  var recipients = <String>[];
  var emailOpened = false;
  var started = false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final requestService = DropboxAccessRequestService(
    DropboxFolderAccessService(dropboxApi),
  );

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        Future<void> openEmail() async {
          if (accountId.isEmpty || recipients.isEmpty) return;
          final opened = await requestService.openRequestEmail(
            recipients: recipients,
            accountId: accountId,
            accountLabel: accountLabel,
            festivalName: workspace.festivalName,
          );
          if (!dialogContext.mounted) return;
          setState(() => emailOpened = opened);
          if (!opened) {
            messenger?.showSnackBar(
              const SnackBar(
                content: Text(
                  'Could not open an email app. Copy the request and send it '
                  'to the festival administrator.',
                ),
              ),
            );
          }
        }

        Future<void> load() async {
          setState(() {
            loading = true;
            error = null;
          });
          try {
            final id = await dropboxApi.auth.ensureAccountId();
            final owners = await requestService.ownerEmailsFor(workspace);
            if (!dialogContext.mounted) return;
            setState(() {
              accountId = id;
              recipients = owners;
              loading = false;
            });
            if (owners.isNotEmpty) {
              await openEmail();
            }
          } catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              loading = false;
              error = e.toString();
            });
          }
        }

        if (!started) {
          started = true;
          load();
        }

        Future<void> copyRequest() async {
          if (accountId.isEmpty) return;
          final message = dropboxAccessRequestMessage(
            accountId: accountId,
            accountLabel: accountLabel,
            festivalName: workspace.festivalName,
          );
          await Clipboard.setData(ClipboardData(text: message));
          messenger?.showSnackBar(
            const SnackBar(
              content: Text(
                'Access request copied. Send it to the festival administrator.',
              ),
            ),
          );
        }

        Future<void> copyId() async {
          if (accountId.isEmpty) return;
          await Clipboard.setData(ClipboardData(text: accountId));
          messenger?.showSnackBar(
            const SnackBar(content: Text('Dropbox account ID copied.')),
          );
        }

        final ownerLine = recipients.isEmpty
            ? 'No owner email was found. Copy the request and send it to the '
                'festival administrator.'
            : emailOpened
                ? 'An email to ${recipients.join(', ')} should now be open. '
                    'Send it so they can grant write access in Dropbox.'
                : 'Email ${recipients.join(', ')} with this Dropbox account ID '
                    'so they can grant write access.';

        return AlertDialog(
          backgroundColor: AppColors.panel,
          title: const Text('Request access'),
          content: SizedBox(
            width: 460,
            child: loading
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        ownerLine,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (error != null) ...[
                        StatusBanner(text: error!, isError: true),
                        const SizedBox(height: 12),
                      ],
                      if (accountId.isNotEmpty)
                        SelectableText(
                          accountId,
                          style: const TextStyle(
                            color: AppColors.heading,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            if (!loading && accountId.isEmpty)
              TextButton(onPressed: load, child: const Text('Retry')),
            if (accountId.isNotEmpty) ...[
              TextButton(onPressed: copyId, child: const Text('Copy ID')),
              if (recipients.isEmpty)
                FilledButton(
                  onPressed: copyRequest,
                  child: const Text('Copy request'),
                )
              else ...[
                TextButton(
                  onPressed: copyRequest,
                  child: const Text('Copy request'),
                ),
                FilledButton(
                  onPressed: openEmail,
                  child: const Text('Email owner'),
                ),
              ],
            ],
          ],
        );
      },
    ),
  );
}

class RequestDropboxAccessBanner extends StatelessWidget {
  const RequestDropboxAccessBanner({
    super.key,
    required this.dropboxApi,
    required this.workspace,
    this.accountLabel = '',
  });

  final DropboxApi dropboxApi;
  final FestivalWorkspace workspace;
  final String accountLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.muted.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'No write access on this festival yet.',
            style: TextStyle(color: AppColors.heading, fontSize: 13),
          ),
          FilledButton(
            onPressed: () => showRequestDropboxAccessDialog(
              context: context,
              dropboxApi: dropboxApi,
              workspace: workspace,
              accountLabel: accountLabel,
            ),
            child: const Text('Request access'),
          ),
        ],
      ),
    );
  }
}
