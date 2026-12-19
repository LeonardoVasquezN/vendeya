import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../auth/repositories/auth_repository.dart';
import '../../caja/screens/caja_screen.dart';
import '../../empresa/models/empresa.dart';
import '../../empresa/models/estado_suscripcion.dart';
import '../../empresa/screens/empresa_screen.dart';
import '../../clientes/screens/clientes_screen.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../../impresion/screens/configurar_impresora_screen.dart';
import '../../productos/screens/productos_screen.dart';
import '../../ventas/screens/historial_screen.dart';
import '../../ventas/screens/pos_screen.dart';
import '../widgets/modulo_tile.dart';
import '../widgets/resumen_plan.dart';

/// Pantalla provisional: muestra la empresa del usuario y permite salir.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _empresas = EmpresaRepository();
  final _auth = AuthRepository();
  late Future<Empresa> _futuro = _cargarEmpresa();
  bool _saliendo = false;

  // Plan: informativo; si falla simplemente no se muestra.
  EstadoSuscripcion? _plan;
  bool _cargandoPlan = true;

  Future<Empresa> _cargarEmpresa() async {
    final e = await _empresas.obtenerMiEmpresa();
    _cargarPlan(e.id);
    return e;
  }

  Future<void> _cargarPlan(String empresaId) async {
    EstadoSuscripcion? plan;
    try {
      plan = await _empresas.obtenerEstadoSuscripcion(empresaId);
    } on AppException {
      plan = null;
    }
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _cargandoPlan = false;
    });
  }

  void _reintentar() => setState(() {
        _cargandoPlan = true;
        _futuro = _cargarEmpresa();
      });

  Future<void> _abrirEmpresa() async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const EmpresaScreen()),
    );
    if (cambio == true && mounted) _reintentar();
  }

  Future<void> _salir() async {
    if (_saliendo) return;
    setState(() => _saliendo = true);
    try {
      await _auth.cerrarSesion();
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _saliendo = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(AppTextos.nombreApp)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: FutureBuilder<Empresa>(
                    future: _futuro,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snap.hasError) {
                        final msg = snap.error is AppException
                            ? (snap.error as AppException).mensaje
                            : 'No se pudo cargar la empresa.';
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 32,
                              color: AppColors.error,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              msg,
                              textAlign: TextAlign.center,
                              style: tema.textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 16),
                            TextButton.icon(
                              onPressed: _reintentar,
                              icon: const Icon(LucideIcons.refreshCw, size: 18),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        );
                      }
                      final e = snap.data!;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Empresa', style: tema.textTheme.bodySmall),
                          const SizedBox(height: 4),
                          Text(
                            e.nombreVisible,
                            style: tema.textTheme.headlineMedium,
                          ),
                          if (e.nombreVisible != e.razonSocial) ...[
                            const SizedBox(height: 4),
                            Text(
                              e.razonSocial,
                              style: tema.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textoSecundario,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                // Reserva su alto mientras carga; si falla, se pliega suave.
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child: _plan != null
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: ResumenPlan(
                            estado: _plan!,
                            onTap: _abrirEmpresa,
                          ),
                        )
                      : SizedBox(height: _cargandoPlan ? 44 : 0),
                ),
                ModuloTile(
                  icono: LucideIcons.shoppingCart,
                  titulo: 'Nueva venta',
                  destacado: true,
                  descripcion: 'Cobrar con el POS',
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const PosScreen())),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.receipt,
                  titulo: 'Ventas',
                  descripcion: 'Historial, reimpresión y anulaciones',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HistorialScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.wallet,
                  titulo: 'Caja',
                  descripcion: 'Turno, resumen del día y reporte',
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const CajaScreen())),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.package,
                  titulo: 'Productos',
                  descripcion: 'Catálogo y precios',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ProductosScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.users,
                  titulo: 'Clientes',
                  descripcion: 'Documentos y contacto',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ClientesScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.printer,
                  titulo: 'Impresora',
                  descripcion: 'Bluetooth y ancho de papel',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ConfigurarImpresoraScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ModuloTile(
                  icono: LucideIcons.building,
                  titulo: 'Mi empresa',
                  descripcion: 'Datos del negocio y series',
                  onTap: _abrirEmpresa,
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _saliendo ? null : _salir,
                  icon: const Icon(LucideIcons.logOut, size: 20),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
