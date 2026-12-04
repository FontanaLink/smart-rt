import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class AuthScreen extends LoginScreen {
  const AuthScreen({super.key});
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;

  List<dynamic> _rtUnits = [];
  String? _selectedRtId;
  bool _loadingRts = true;

  @override
  void initState() {
    super.initState();
    _fetchRtUnits();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchRtUnits() async {
    try {
      final res = await Supabase.instance.client
          .from('rt_units')
          .select('id, name, code')
          .order('name');
      final list = res as List<dynamic>;
      if (mounted) {
        setState(() {
          _rtUnits = list;
          if (list.isNotEmpty) {
            final firstMap = Map<String, dynamic>.from(list.first as Map);
            _selectedRtId = firstMap['id']?.toString();
          }
          _loadingRts = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingRts = false);
      }
    }
  }

  void _showMessage(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? const Color(0xFFFF3B5C) : const Color(0xFF00B894),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    final supabase = Supabase.instance.client;
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    try {
      if (_isSignUp) {
        final fullName = _nameCtrl.text.trim();
        final res = await supabase.auth.signUp(
          email: email,
          password: password,
          data: {
            'full_name': fullName,
            if (_selectedRtId != null) 'rt_id': _selectedRtId,
          },
        );
        if (res.session == null) {
          _showMessage('Pendaftaran berhasil! Silakan masuk dengan akun Anda.');
          if (mounted) setState(() => _isSignUp = false);
        } else {
          _showMessage('Selamat datang di SMART RT, ' + fullName + '!');
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: email,
          password: password,
        );
      }
    } on AuthException catch (e) {
      _showMessage(e.message, isError: true);
    } catch (e) {
      _showMessage('Terjadi kesalahan: ' + e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendMagicLink() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showMessage('Masukkan alamat email yang valid terlebih dahulu.', isError: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signInWithOtp(email: email);
      _showMessage('Tautan ajaib telah dikirim ke ' + email + '. Cek kotak masuk Anda.');
    } on AuthException catch (e) {
      _showMessage(e.message, isError: true);
    } catch (e) {
      _showMessage('Gagal mengirim tautan: ' + e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const cyan = Color(0xFF00E5FF);
    const emerald = Color(0xFF00FFA3);

    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      body: Stack(
        children: [
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [cyan.withValues(alpha: 0.22), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            right: -90,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [emerald.withValues(alpha: 0.18), Colors.transparent],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121826).withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: cyan.withValues(alpha: 0.28),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: cyan.withValues(alpha: 0.08),
                              blurRadius: 32,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  gradient: const LinearGradient(
                                    colors: [cyan, emerald],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: cyan.withValues(alpha: 0.35),
                                      blurRadius: 20,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.apartment_rounded,
                                  color: Color(0xFF090D16),
                                  size: 36,
                                ),
                              ),
                              const SizedBox(height: 18),
                              ShaderMask(
                                shaderCallback: (bounds) => const LinearGradient(
                                  colors: [Colors.white, cyan, emerald],
                                ).createShader(bounds),
                                child: const Text(
                                  'SMART RT',
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 2.0,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _isSignUp
                                    ? 'Registrasi Mandiri Warga & Pengurus'
                                    : 'Portal Digital Lingkungan Terpadu',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.65),
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF090D16).withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () => setState(() => _isSignUp = false),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 220),
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(10),
                                            gradient: !_isSignUp
                                                ? const LinearGradient(colors: [cyan, emerald])
                                                : null,
                                          ),
                                          child: Text(
                                            'Masuk',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: !_isSignUp
                                                  ? const Color(0xFF090D16)
                                                  : Colors.white70,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () => setState(() => _isSignUp = true),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 220),
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(10),
                                            gradient: _isSignUp
                                                ? const LinearGradient(colors: [cyan, emerald])
                                                : null,
                                          ),
                                          child: Text(
                                            'Daftar Akun',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: _isSignUp
                                                  ? const Color(0xFF090D16)
                                                  : Colors.white70,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),
                              if (_isSignUp) ...[
                                TextFormField(
                                  controller: _nameCtrl,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: _inputDecoration(
                                    label: 'Nama Lengkap',
                                    icon: Icons.person_outline_rounded,
                                  ),
                                  validator: (v) => (_isSignUp && (v == null || v.trim().isEmpty))
                                      ? 'Nama lengkap wajib diisi'
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                if (!_loadingRts && _rtUnits.isNotEmpty) ...[
                                  DropdownButtonFormField<String>(
                                    value: _selectedRtId,
                                    dropdownColor: const Color(0xFF161E31),
                                    style: const TextStyle(color: Colors.white),
                                    decoration: _inputDecoration(
                                      label: 'Wilayah RT',
                                      icon: Icons.location_city_rounded,
                                    ),
                                    items: _rtUnits.map((raw) {
                                      final rt = Map<String, dynamic>.from(raw as Map);
                                      final idStr = rt['id'].toString();
                                      final labelStr = (rt['name'] ?? 'RT').toString();
                                      return DropdownMenuItem<String>(
                                        value: idStr,
                                        child: Text(labelStr),
                                      );
                                    }).toList(),
                                    onChanged: (val) => setState(() => _selectedRtId = val),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                              ],
                              TextFormField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                style: const TextStyle(color: Colors.white),
                                decoration: _inputDecoration(
                                  label: 'Email',
                                  icon: Icons.alternate_email_rounded,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Email wajib diisi';
                                  if (!v.contains('@')) return 'Format email tidak valid';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _passwordCtrl,
                                obscureText: _obscurePassword,
                                style: const TextStyle(color: Colors.white),
                                decoration: _inputDecoration(
                                  label: 'Password',
                                  icon: Icons.lock_outline_rounded,
                                  suffix: IconButton(
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: Colors.white54,
                                      size: 20,
                                    ),
                                    onPressed: () =>
                                        setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty) return 'Password wajib diisi';
                                  if (v.length < 6) return 'Minimal 6 karakter';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 22),
                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    gradient: const LinearGradient(colors: [cyan, emerald]),
                                    boxShadow: [
                                      BoxShadow(
                                        color: cyan.withValues(alpha: 0.3),
                                        blurRadius: 16,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Color(0xFF090D16),
                                            ),
                                          )
                                        : Text(
                                            _isSignUp ? 'Daftar Sekarang' : 'Masuk ke SMART RT',
                                            style: const TextStyle(
                                              color: Color(0xFF090D16),
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              if (!_isSignUp) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  height: 46,
                                  child: OutlinedButton.icon(
                                    onPressed: _isLoading ? null : _sendMagicLink,
                                    icon: const Icon(Icons.auto_awesome, size: 18, color: cyan),
                                    label: const Text(
                                      'Kirim Tautan Ajaib',
                                      style: TextStyle(
                                        color: cyan,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: cyan.withValues(alpha: 0.45)),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffix,
  }) {
    const cyan = Color(0xFF00E5FF);
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 14),
      prefixIcon: Icon(icon, color: cyan, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFF090D16).withValues(alpha: 0.65),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: cyan, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFFF3B5C)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFFF3B5C), width: 1.5),
      ),
    );
  }
}
