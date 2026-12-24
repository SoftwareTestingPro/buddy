import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/india_location_data.dart';
import '../../models/user_profile.dart';
import '../../services/buddy_repository.dart';
import '../../data/app_data.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import '../../widgets/app_avatar.dart';

class ProfileSetupScreen extends StatefulWidget {
  final UserProfile initialProfile;
  final bool isInitialSetup;

  const ProfileSetupScreen({
    super.key,
    required this.initialProfile,
    this.isInitialSetup = false,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _bioController;
  String? _selectedState;
  String? _selectedCity;
  String? _selectedGender;
  DateTime? _selectedDob;
  String _avatarUrl = '';
  List<String> _photos = [];
  String? _avatarError;
  String? _dobError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProfile;
    _nameController = TextEditingController(text: p.fullName);
    _phoneController = TextEditingController(text: p.phoneNumber);
    _bioController = TextEditingController(text: p.bio);
    
    // Initialize State & City cascading defaults
    if (p.state.isNotEmpty && indiaStatesAndDistricts.containsKey(p.state)) {
      _selectedState = p.state;
      final citiesInState = indiaStatesAndDistricts[_selectedState] ?? [];
      if (p.city.isNotEmpty && citiesInState.contains(p.city)) {
        _selectedCity = p.city;
      } else {
        _selectedCity = null;
      }
    } else {
      _selectedState = null;
      _selectedCity = null;
    }

    _avatarUrl = p.avatarUrl;
    _photos = List<String>.from(p.allPhotos);
    _selectedGender = p.gender.isNotEmpty ? p.gender : null;
    _selectedDob = p.dateOfBirth;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 8 : 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Upload Profile Picture',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                const SizedBox(height: 6),
                const Text(
                  'A clear profile picture helps buddies and clients trust your identity.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt_rounded, color: AppTheme.primary),
                  ),
                  title: const Text('Capture from Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Take a fresh selfie with your camera'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _pickOrCaptureImage(fromCamera: true);
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.secondary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_library_rounded, color: AppTheme.secondary),
                  ),
                  title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Select a photo from your device storage'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _pickOrCaptureImage(fromCamera: false);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _pickOrCaptureImage({required bool fromCamera}) {
    // Cross-platform input element triggers native camera or gallery
    final input = html.FileUploadInputElement();
    input.accept = 'image/*';
    if (fromCamera) {
      input.setAttribute('capture', 'user');
    }
    input.click();

    input.onChange.listen((e) {
      final files = input.files;
      if (files != null && files.isNotEmpty) {
        final file = files[0];
        final reader = html.FileReader();
        reader.readAsDataUrl(file);
        reader.onLoadEnd.listen((loadEvent) {
          final res = reader.result;
          if (res != null && mounted) {
            setState(() {
              _avatarUrl = res.toString();
              _avatarError = null;
            });
          }
        });
      }
    });
  }

  void _pickPhoto({int? replaceIndex}) {
    if (replaceIndex == null && _photos.length >= 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 6 photos allowed.')),
      );
      return;
    }
    final input = html.FileUploadInputElement()..accept = 'image/*';
    input.click();
    input.onChange.listen((e) {
      final files = input.files;
      if (files != null && files.isNotEmpty) {
        final file = files[0];
        final reader = html.FileReader();
        reader.readAsDataUrl(file);
        reader.onLoadEnd.listen((loadEvent) {
          final res = reader.result;
          if (res != null && mounted) {
            final dataUrl = res.toString();
            setState(() {
              if (replaceIndex != null && replaceIndex < _photos.length) {
                _photos[replaceIndex] = dataUrl;
              } else if (_photos.length < 6) {
                _photos.add(dataUrl);
              }
              _avatarUrl = _photos.isNotEmpty ? _photos.first : '';
              _avatarError = null;
            });
          }
        });
      }
    });
  }

  void _setDefaultPhoto(int index) {
    if (index < 0 || index >= _photos.length) return;
    setState(() {
      final chosen = _photos.removeAt(index);
      _photos.insert(0, chosen);
      _avatarUrl = _photos.first;
    });
  }

  void _removePhoto(int index) {
    if (_photos.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least 1 profile photo is required.')),
      );
      return;
    }
    setState(() {
      _photos.removeAt(index);
      _avatarUrl = _photos.first;
    });
  }

  void _showPhotoActions(int index) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index != 0)
              ListTile(
                leading: const Icon(Icons.star_rounded, color: AppTheme.primary),
                title: const Text('Set as Default Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _setDefaultPhoto(index);
                },
              ),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Replace Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto(replaceIndex: index);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: _photos.length <= 1 ? Colors.grey : Colors.red,
              ),
              title: Text(
                'Remove Photo',
                style: TextStyle(
                  color: _photos.length <= 1 ? Colors.grey : Colors.red,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _removePhoto(index);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    final formValid = _formKey.currentState!.validate();
    bool hasCustomError = false;

    if (_avatarUrl.trim().isEmpty) {
      setState(() {
        _avatarError = 'Profile picture is mandatory. Please upload your photo.';
      });
      hasCustomError = true;
    } else {
      if (_avatarError != null) setState(() => _avatarError = null);
    }

    if (_selectedDob == null) {
      setState(() {
        _dobError = 'Please select your date of birth as per Aadhaar';
      });
      hasCustomError = true;
    } else {
      if (_dobError != null) setState(() => _dobError = null);
    }

    if (!formValid || hasCustomError) return;
    setState(() => _isSaving = true);

    final updated = widget.initialProfile.copyWith(
      fullName: _nameController.text.trim(),
      phoneNumber: _phoneController.text.trim(),
      state: _selectedState ?? '',
      city: _selectedCity ?? '',
      gender: _selectedGender ?? '',
      dateOfBirth: _selectedDob,
      avatarUrl: _photos.isNotEmpty ? _photos.first : _avatarUrl,
      galleryPhotos: _photos,
      bio: _bioController.text.trim(),
    );

    await BuddyRepository.instance.updateProfile(updated);

    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.isInitialSetup
              ? 'Profile created successfully! Welcome to Buddy.'
              : 'Profile updated successfully!',
        ),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
    // If opened as initial mandatory profile setup, replacing route or popping to home
    if (widget.isInitialSetup) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const HomeScreen()),
        (route) => false,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSetup = widget.isInitialSetup;
    return Scaffold(
      appBar: AppBar(
        title: Text(isSetup ? 'Complete Your Profile' : 'Edit Profile'),
        automaticallyImplyLeading: !isSetup,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Mandatory Profile Picture Section
                  Center(
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            GestureDetector(
                              onTap: _showImagePickerOptions,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _avatarError != null ? Colors.red : AppTheme.primary,
                                    width: _avatarError != null ? 3 : 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (_avatarError != null ? Colors.red : AppTheme.primary).withValues(alpha: 0.2),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: AppAvatar(
                                  avatarUrl: _photos.isNotEmpty ? _photos.first : _avatarUrl,
      galleryPhotos: _photos,
                                  name: _nameController.text.trim().isNotEmpty
                                      ? _nameController.text.trim()
                                      : widget.initialProfile.fullName,
                                  radius: 50,
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: GestureDetector(
                                onTap: _showImagePickerOptions,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    gradient: AppTheme.primaryGradient,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.primary.withValues(alpha: 0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 18),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _showImagePickerOptions,
                          icon: const Icon(Icons.upload_file_rounded, size: 16),
                          label: Text(
                            _avatarUrl.isNotEmpty ? 'Change Profile Picture' : 'Upload Profile Picture *',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                        if (_avatarError != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _avatarError!,
                            style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Your Photos (${_photos.length}/6)',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 82,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _photos.length < 6 ? _photos.length + 1 : _photos.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              if (index == _photos.length && _photos.length < 6) {
                                return GestureDetector(
                                  onTap: () => _pickPhoto(),
                                  child: Container(
                                    width: 72,
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppTheme.primary.withValues(alpha: 0.35),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.add_a_photo_rounded, color: AppTheme.primary, size: 22),
                                        SizedBox(height: 4),
                                        Text(
                                          'Add',
                                          style: TextStyle(
                                            color: AppTheme.primary,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              final isDefault = index == 0;
                              return GestureDetector(
                                onTap: () => _showPhotoActions(index),
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: Image.network(
                                        _photos[index],
                                        width: 72,
                                        height: 82,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    if (isDefault)
                                      Positioned(
                                        bottom: 4,
                                        left: 4,
                                        right: 4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primary.withValues(alpha: 0.9),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Text(
                                            'Default',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (widget.initialProfile.email.isNotEmpty) ...[
                    TextFormField(
                      initialValue: widget.initialProfile.email,
                      enabled: false,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Full Name (As per Aadhaar) *',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter your name as per Aadhaar' : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    borderRadius: BorderRadius.circular(16),
                    dropdownColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.textSecondary),
                    value: _selectedGender,
                    hint: const Text('Select Gender'),
                    decoration: const InputDecoration(
                      labelText: 'Gender *',
                      prefixIcon: Icon(Icons.people_outline_rounded),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Male', child: Text('Male')),
                      DropdownMenuItem(value: 'Female', child: Text('Female')),
                    ],
                    validator: (val) => (val == null || val.isEmpty) ? 'Please select your gender' : null,
                    onChanged: (val) {
                      setState(() => _selectedGender = val);
                    },
                  ),
                  const SizedBox(height: 16),

                  // Official Date of Birth & Live Age in Years & Months
                  Builder(
                    builder: (context) {
                      String ageText = '';
                      if (_selectedDob != null) {
                        final now = DateTime.now();
                        int years = now.year - _selectedDob!.year;
                        int months = now.month - _selectedDob!.month;
                        if (now.day < _selectedDob!.day) {
                          months--;
                        }
                        if (months < 0) {
                          years--;
                          months += 12;
                        }
                        ageText = '$years Years, $months Months';
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () async {
                              final now = DateTime.now();
                              final initial = _selectedDob ?? DateTime(now.year - 22, now.month, now.day);
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: initial,
                                firstDate: DateTime(1930),
                                lastDate: DateTime(now.year - 18, now.month, now.day), // Must be at least 18
                                helpText: 'SELECT DATE OF BIRTH (AS PER AADHAAR)',
                              );
                              if (picked != null) {
                                setState(() {
                                  _selectedDob = picked;
                                  _dobError = null;
                                });
                              }
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _dobError != null ? Colors.red.shade400 : AppTheme.cardBorder,
                                  width: _dobError != null ? 1.5 : 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.cake_outlined, size: 20, color: AppTheme.primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Date of Birth (As per Aadhaar) *',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.textSecondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Text(
                                              _selectedDob != null
                                                  ? '${_selectedDob!.day.toString().padLeft(2, '0')}/${_selectedDob!.month.toString().padLeft(2, '0')}/${_selectedDob!.year}'
                                                  : 'Tap to select date',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: _selectedDob != null ? AppTheme.textPrimary : AppTheme.textMuted,
                                              ),
                                            ),
                                            if (ageText.isNotEmpty) ...[
                                              const SizedBox(width: 10),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFEFF6FF),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  ageText,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF2563EB),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.calendar_today_rounded, size: 18, color: AppTheme.primary),
                                ],
                              ),
                            ),
                          ),
                          if (_dobError != null) ...[
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: Text(
                                _dobError!,
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number *',
                      hintText: '9876543210',
                      prefixText: '+91 ',
                      prefixIcon: Icon(Icons.phone_android_rounded),
                      helperText: 'Your mobile number is kept private and is never shared with anyone.',
                      helperMaxLines: 2,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Please enter mobile number';
                      if (v.trim().length < 10) return 'Mobile number must be exactly 10 digits';
                      return null;
                    },
                    onChanged: (v) {
                      if (v.trim().length == 10) {
                        _formKey.currentState?.validate();
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  // Cascading State & City Dropdowns
                  DropdownButtonFormField<String>(
                    borderRadius: BorderRadius.circular(16),
                    dropdownColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.textSecondary),
                    value: _selectedState,
                    hint: const Text('Select State'),
                    decoration: const InputDecoration(
                      labelText: 'State *',
                      prefixIcon: Icon(Icons.map_outlined),
                    ),
                    items: indiaStatesAndDistricts.keys.map((st) {
                      return DropdownMenuItem(value: st, child: Text(st));
                    }).toList(),
                    validator: (val) => (val == null || val.isEmpty) ? 'Please select your state' : null,
                    onChanged: (val) {
                      if (val != null && val != _selectedState) {
                        setState(() {
                          _selectedState = val;
                          _selectedCity = null; // Reset city to Select when state changes
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    borderRadius: BorderRadius.circular(16),
                    dropdownColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.textSecondary),
                    value: (_selectedState != null && (indiaStatesAndDistricts[_selectedState]?.contains(_selectedCity) ?? false))
                        ? _selectedCity
                        : null,
                    hint: Text(_selectedState == null ? 'Select State First' : 'Select City / District'),
                    decoration: const InputDecoration(
                      labelText: 'City / District *',
                      prefixIcon: Icon(Icons.location_city_outlined),
                    ),
                    items: _selectedState != null
                        ? (indiaStatesAndDistricts[_selectedState] ?? []).map((ct) {
                            return DropdownMenuItem(value: ct, child: Text(ct));
                          }).toList()
                        : [],
                    validator: (val) => (val == null || val.isEmpty) ? 'Please select your city / district' : null,
                    onChanged: _selectedState == null
                        ? null
                        : (val) {
                            if (val != null) setState(() => _selectedCity = val);
                          },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _bioController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'About You / Bio *',
                      hintText: 'Enthusiastic explorer excited to find new companions and hangout plans.',
                      alignLabelWithHint: true,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a brief bio about yourself' : null,
                  ),
                  const SizedBox(height: 28),
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveProfile,
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Text(widget.isInitialSetup ? 'Save & Finish Setup' : 'Update Profile'),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
