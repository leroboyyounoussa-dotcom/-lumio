import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import 'profile_repository.dart';
import 'profile_widgets.dart';

class EditProfileScreen extends StatefulWidget {
  final Profile profile;
  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _repo = ProfileRepository();
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  String? _newAvatarUrl;
  bool _saving = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile.fullName);
    _username = TextEditingController(text: widget.profile.username);
    _bio = TextEditingController(text: widget.profile.bio);
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        imageQuality: 85,
      );
      if (x == null) return;
      setState(() => _uploading = true);
      final bytes = await x.readAsBytes();
      final url = await _repo.uploadAvatar(bytes);
      if (!mounted) return;
      setState(() => _newAvatarUrl = url);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await _repo.updateProfile(
        fullName: _name.text,
        username: _username.text,
        bio: _bio.text,
        avatarUrl: _newAvatarUrl,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Modifier le profil')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(
              children: [
                GestureDetector(
                  onTap: _uploading ? null : _pickAvatar,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      UserAvatar(
                        url: _newAvatarUrl ?? widget.profile.avatarUrl,
                        name: _name.text,
                        radius: 52,
                      ),
                      if (_uploading)
                        const CircularProgressIndicator()
                      else
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: cs.primary,
                            child: Icon(Icons.camera_alt,
                                size: 16, color: cs.onPrimary),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _uploading ? null : _pickAvatar,
                  child: const Text('Changer la photo'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Nom complet',
                      prefixIcon: Icon(Icons.person_outline)),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Entrez votre nom'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _username,
                  autocorrect: false,
                  decoration: const InputDecoration(
                      labelText: 'Identifiant unique',
                      prefixText: '@',
                      prefixIcon: Icon(Icons.alternate_email)),
                  validator: (v) {
                    final s = (v ?? '').trim().toLowerCase();
                    return RegExp(r'^[a-z0-9_.]{3,30}$').hasMatch(s)
                        ? null
                        : '3 à 30 caractères : lettres, chiffres, _ ou .';
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _bio,
                  maxLength: 300,
                  maxLines: 4,
                  minLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Biographie', alignLabelWithHint: true),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: (_saving || _uploading) ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Text('Enregistrer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
