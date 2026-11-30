import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';

/// Kütüphanem'in üstündeki arama çubuğu. Yazdıkça [onChanged] çağrılır;
/// süzme işini ekran [LibraryStore.filterAndSort] ile yapar. Metin
/// [controller]'da durduğu için çubuk yeniden çizilse de arama kaybolmaz.
class LibrarySearchBar extends StatelessWidget {
  const LibrarySearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  void _clear() {
    controller.clear();
    onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          cursorColor: AppColors.red,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Kütüphanende ara (ad, yazar, yönetmen)',
            hintStyle: const TextStyle(
                color: AppColors.textSecondary, fontSize: 14),
            prefixIcon: const Icon(Icons.search,
                size: 20, color: AppColors.textSecondary),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Aramayı temizle',
                    icon: const Icon(Icons.close,
                        size: 18, color: AppColors.textSecondary),
                    onPressed: _clear,
                  ),
            filled: true,
            fillColor: AppColors.card,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: AppColors.divider),
            ),
          ),
        ),
      ),
    );
  }
}
