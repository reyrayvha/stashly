import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/bau_text_field.dart';
import 'family_plan_providers.dart';
import 'family_validation.dart';

/// Sheet isi slot (`member == null`, FAM-004) atau ubah nama / kosongkan slot (FAM-006). Mengembalikan pesan
/// sukses bila tersimpan, null bila ditutup. Pemanggil yang menampilkan toast.
Future<String?> showMemberSheet(
  BuildContext context, {
  required FamilyPlan plan,
  FamilyPlanMember? member,
}) => showBauSheet<String>(
  context,
  title: member == null ? 'Isi slot' : 'Ubah anggota',
  builder: (_) => _MemberSheet(plan: plan, member: member),
);

class _MemberSheet extends ConsumerStatefulWidget {
  const _MemberSheet({required this.plan, this.member});

  final FamilyPlan plan;
  final FamilyPlanMember? member;

  @override
  ConsumerState<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends ConsumerState<_MemberSheet> {
  late final _name = TextEditingController(
    text: widget.member?.displayName ?? '',
  );
  bool _busy = false;
  String? _nameError;
  String? _banner;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _fail(Object e) {
    final failure = ApiFailure.from(e);
    if (!mounted) return;
    if (failure is NotFoundFailure || failure is ConflictFailure) {
      ref.invalidate(familyPlansProvider);
    }
    setState(() {
      _busy = false;
      if (failure is ValidationFailure &&
          failure.fields['display_name'] != null) {
        _nameError = failure.fields['display_name'];
      } else {
        _banner = failure.message;
      }
    });
  }

  Future<void> _save() async {
    final error = validateMemberName(_name.text);
    setState(() {
      _nameError = error;
      _banner = null;
    });
    if (error != null) return;
    setState(() => _busy = true);
    final api = ref.read(apiProvider).familyPlans;
    final body = MemberName(displayName: _name.text.trim());
    try {
      final m = widget.member;
      if (m == null) {
        await api.addFamilyPlanMember(planId: widget.plan.id, body: body);
      } else if (body.displayName == m.displayName) {
        if (mounted) Navigator.of(context).pop();
        return;
      } else {
        await api.renameFamilyPlanMember(
          planId: widget.plan.id,
          memberId: m.id,
          body: body,
        );
      }
      ref.invalidate(familyPlansProvider);
      if (!mounted) return;
      Navigator.of(context)
          .pop(m == null ? 'Anggota ditambahkan.' : 'Nama disimpan.');
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> _clear() async {
    final m = widget.member!;
    final ok = await showBauDialog(
      context,
      title: 'Kosongkan slot?',
      message:
          '"${m.displayName}" dihapus dari plan, termasuk riwayat status bayarnya.',
      confirmLabel: 'Kosongkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .familyPlans
          .removeFamilyPlanMember(planId: widget.plan.id, memberId: m.id);
      ref.invalidate(familyPlansProvider);
      if (!mounted) return;
      Navigator.of(context).pop('Slot dikosongkan.');
    } on Object catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.member != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
        BauTextField(
          label: 'Nama anggota',
          controller: _name,
          maxLength: memberNameMax,
          errorText: _nameError,
          enabled: !_busy,
        ),
        BauButton(
          label: editing ? 'Simpan' : 'Isi slot',
          onPressed: _busy ? null : _save,
          loading: _busy,
        ),
        if (editing)
          BauButton(
            label: 'Kosongkan slot',
            variant: BauButtonVariant.danger,
            onPressed: _busy ? null : _clear,
          ),
      ],
    );
  }
}
