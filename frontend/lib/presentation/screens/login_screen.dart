import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/http_auth_repository.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/auth_exception.dart';

// Pantalla de inicio de sesion unificado con paso de demostracion Microsoft Authenticator
class LoginScreen extends StatefulWidget {
  final ValueChanged<UsuarioSesion> onLoginExitoso;
  final AuthRepository? authRepository;
  final String? mensajeSesionExpirada;

  const LoginScreen({
    super.key,
    required this.onLoginExitoso,
    this.authRepository,
    this.mensajeSesionExpirada,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _correoController = TextEditingController();
  final TextEditingController _claveController = TextEditingController();
  final FocusNode _claveFocusNode = FocusNode();

  late final AuthRepository _authRepository;

  bool _claveVisible = false;
  bool _cargando = false;
  String _error = '';
  String _correoError = '';
  DesafioMfa? _desafioMfa;

  @override
  void initState() {
    super.initState();
    _authRepository = widget.authRepository ??
        HttpAuthRepository(apiClient: ApiClient(reloj: DateTime.now));
  }

  @override
  void dispose() {
    _claveController.clear();
    _correoController.dispose();
    _claveController.dispose();
    _claveFocusNode.dispose();
    super.dispose();
  }

  // Limpia la contrasena de memoria y oculta su visibilidad por seguridad
  void _limpiarCampoContrasena() {
    _claveController.clear();
    _claveVisible = false;
  }

  // Valida credenciales y solicita el paso de verificacion simulado con Microsoft Authenticator
  Future<void> _iniciarSesion() async {
    if (_cargando) {
      return;
    }

    final String correo = _correoController.text.trim().toLowerCase();
    final String clave = _claveController.text;

    if (correo.isEmpty) {
      setState(() {
        _correoError = 'Ingresa tu correo institucional.';
        _error = '';
      });
      return;
    }

    if (!esCorreoInstitucionalAprobado(correo)) {
      setState(() {
        _correoError = 'Correo institucional no valido.';
        _error = '';
      });
      return;
    }

    if (clave.isEmpty) {
      setState(() {
        _correoError = '';
        _error = 'Ingresa tu contrasena.';
      });
      return;
    }

    if (clave.length < 8 || utf8.encode(clave).length > 72) {
      setState(() {
        _correoError = '';
        _error = 'La contrasena debe tener entre 8 y 72 caracteres.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _correoError = '';
      _error = '';
    });

    try {
      final DesafioMfa desafio = await _authRepository.solicitarDesafioMfa(
        correo: correo,
        password: clave,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _limpiarCampoContrasena();
        _desafioMfa = desafio;
      });
    } on AuthException catch (excepcion) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = excepcion.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible iniciar sesion. Intenta nuevamente.';
      });
    }
  }

  // Confirma la aprobacion simulada en Microsoft Authenticator y emite la sesion de 48h
  Future<void> _confirmarMicrosoftAuthenticator() async {
    final DesafioMfa? desafio = _desafioMfa;
    if (_cargando || desafio == null) {
      return;
    }

    setState(() {
      _cargando = true;
      _error = '';
    });

    try {
      final UsuarioSesion sesion = await _authRepository.confirmarDesafioMfa(
        desafio,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _limpiarCampoContrasena();
      });
      widget.onLoginExitoso(sesion);
    } on AuthException catch (excepcion) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _desafioMfa = null;
        _limpiarCampoContrasena();
        _error = excepcion.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible completar la verificacion.';
      });
    }
  }

  // Regresa al formulario de credenciales limpiando la contrasena previa
  void _cancelarDesafioMfa() {
    if (_cargando) {
      return;
    }
    setState(() {
      _desafioMfa = null;
      _error = '';
      _limpiarCampoContrasena();
    });
  }

  // Construye el borde plano coherente con el tema institucional
  OutlineInputBorder _construirBordeCampo(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  // Construye el contenido de la tarjeta para el paso de credenciales
  Widget _construirFormularioCredenciales({
    required ThemeData theme,
    required Color textPrimary,
    required Color borderColor,
    required Color fieldFillColor,
    required Color primaryColor,
  }) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.mensajeSesionExpirada != null &&
              widget.mensajeSesionExpirada!.isNotEmpty) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: fieldFillColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                widget.mensajeSesionExpirada!,
                style: theme.textTheme.bodySmall?.copyWith(color: textPrimary),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const Key('login-correo-field'),
            controller: _correoController,
            enabled: !_cargando,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
            ],
            autofillHints: const <String>[AutofillHints.email],
            onChanged: (_) {
              if (_correoError.isNotEmpty || _error.isNotEmpty) {
                setState(() {
                  _correoError = '';
                  _error = '';
                });
              }
            },
            onSubmitted: (_) => _claveFocusNode.requestFocus(),
            decoration: InputDecoration(
              labelText: 'Correo institucional',
              errorText: _correoError.isNotEmpty ? _correoError : null,
              errorStyle: const TextStyle(color: AppColors.statusError),
              errorMaxLines: 2,
              prefixIcon: const Icon(Icons.mail_outline),
              filled: true,
              fillColor: fieldFillColor,
              border: _construirBordeCampo(borderColor),
              enabledBorder: _construirBordeCampo(borderColor),
              focusedBorder: _construirBordeCampo(primaryColor, width: 1.5),
              errorBorder: _construirBordeCampo(AppColors.statusError),
              focusedErrorBorder: _construirBordeCampo(
                AppColors.statusError,
                width: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('login-clave-field'),
            controller: _claveController,
            focusNode: _claveFocusNode,
            enabled: !_cargando,
            obscureText: !_claveVisible,
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            maxLength: 72,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.password],
            onChanged: (_) {
              if (_error.isNotEmpty) {
                setState(() {
                  _error = '';
                });
              }
            },
            onSubmitted: (_) => _iniciarSesion(),
            decoration: InputDecoration(
              labelText: 'Contraseña',
              counterText: '',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                key: const Key('login-toggle-password'),
                onPressed: _cargando
                    ? null
                    : () {
                        setState(() {
                          _claveVisible = !_claveVisible;
                        });
                      },
                tooltip: _claveVisible
                    ? 'Ocultar contraseña'
                    : 'Mostrar contraseña',
                icon: Icon(
                  _claveVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              filled: true,
              fillColor: fieldFillColor,
              border: _construirBordeCampo(borderColor),
              enabledBorder: _construirBordeCampo(borderColor),
              focusedBorder: _construirBordeCampo(primaryColor, width: 1.5),
            ),
          ),
          if (_error.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              _error,
              key: const Key('login-error-text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.statusError,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 46,
            child: FilledButton(
              key: const Key('login-submit-button'),
              onPressed: _cargando ? null : _iniciarSesion,
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: _cargando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Iniciar sesion',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // Construye el paso simulado de aprobacion con Microsoft Authenticator
  Widget _construirPasoMicrosoftAuthenticator({
    required DesafioMfa desafio,
    required ThemeData theme,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderColor,
    required Color fieldFillColor,
    required Color primaryColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.phonelink_lock_outlined, size: 20, color: primaryColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Microsoft Authenticator',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: fieldFillColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                'Verificacion',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          desafio.correoInstitucional,
          style: theme.textTheme.bodySmall?.copyWith(
            color: textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Aprobar solicitud de inicio de sesion',
          style: theme.textTheme.titleMedium?.copyWith(
            color: textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Abre la app Microsoft Authenticator en tu dispositivo y selecciona el numero que aparece abajo.',
          style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          decoration: BoxDecoration(
            color: fieldFillColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: borderColor),
          ),
          child: Center(
            child: Text(
              desafio.codigoVerificacion,
              key: const Key('mfa-verification-code'),
              style: theme.textTheme.displaySmall?.copyWith(
                color: textPrimary,
                fontWeight: FontWeight.w800,
                letterSpacing: 4,
              ),
            ),
          ),
        ),
        if (_error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _error,
            key: const Key('login-error-text'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.statusError,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          height: 46,
          child: FilledButton(
            key: const Key('mfa-approve-button'),
            onPressed: _cargando ? null : _confirmarMicrosoftAuthenticator,
            style: FilledButton.styleFrom(
              elevation: 0,
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: _cargando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Aprobar solicitud',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          key: const Key('mfa-cancel-button'),
          onPressed: _cargando ? null : _cancelarDesafioMfa,
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: const Text('Usar otra cuenta'),
        ),
        const SizedBox(height: 6),
        Text(
          'Solicitud valida por 2 minutos. Revisa el codigo en tu aplicacion autenticadora.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color fieldFillColor = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.lightSurfaceMuted;
    final Color primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            final double horizontalPadding = width < 700 ? 16 : 28;
            final double verticalPadding = width < 700 ? 20 : 32;
            final double cardMaxWidth = width >= 1600 ? 500 : 480;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - (verticalPadding * 2))
                      .clamp(0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: cardMaxWidth),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // Encabezado institucional sobrio con escudo UAA
                        Center(
                          child: Image.asset(
                            AppConstants.logoUaaLightAsset,
                            height: 64,
                            fit: BoxFit.contain,
                            errorBuilder:
                                (
                                  BuildContext context,
                                  Object error,
                                  StackTrace? stackTrace,
                                ) {
                                  return Icon(
                                    Icons.school_outlined,
                                    size: 48,
                                    color: primaryColor,
                                  );
                                },
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Bienvenido',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Portal Academico',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: textSecondary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        // Tarjeta plana sin sombras con formulario o paso MFA
                        Card(
                          elevation: 0,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: _desafioMfa == null
                                ? _construirFormularioCredenciales(
                                    theme: theme,
                                    textPrimary: textPrimary,
                                    borderColor: borderColor,
                                    fieldFillColor: fieldFillColor,
                                    primaryColor: primaryColor,
                                  )
                                : _construirPasoMicrosoftAuthenticator(
                                    desafio: _desafioMfa!,
                                    theme: theme,
                                    textPrimary: textPrimary,
                                    textSecondary: textSecondary,
                                    borderColor: borderColor,
                                    fieldFillColor: fieldFillColor,
                                    primaryColor: primaryColor,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
