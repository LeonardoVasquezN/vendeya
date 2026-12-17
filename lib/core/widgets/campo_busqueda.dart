import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../constants/app_colors.dart';

/// Campo de búsqueda instantánea con botón para limpiar.
class CampoBusqueda extends StatelessWidget {
  const CampoBusqueda({
    super.key,
    required this.controlador,
    required this.hint,
    required this.onCambio,
  });

  final TextEditingController controlador;
  final String hint;
  final ValueChanged<String> onCambio;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controlador,
      onChanged: onCambio,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(LucideIcons.search,
            size: 20, color: AppColors.textoSecundario),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controlador,
          builder: (_, v, _) => v.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Limpiar',
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: () {
                    controlador.clear();
                    onCambio('');
                  },
                ),
        ),
      ),
    );
  }
}
