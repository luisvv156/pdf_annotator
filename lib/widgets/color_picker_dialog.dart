import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class ColorPickerDialog extends StatelessWidget {
  final Color initialColor;

  const ColorPickerDialog({super.key, required this.initialColor});

  @override
  Widget build(BuildContext context) {
    Color pickedColor = initialColor;

    return AlertDialog(
      title: const Text('Seleccionar color'),
      content: SingleChildScrollView(
        child: BlockPicker(
          pickerColor: initialColor,
          onColorChanged: (color) {
            pickedColor = color;
          },
          availableColors: const [
            Colors.yellow,
            Colors.green,
            Colors.blue,
            Colors.red,
            Colors.purple,
            Colors.orange,
            Colors.pink,
            Colors.teal,
            Colors.amber,
            Colors.lime,
            Colors.indigo,
            Colors.brown,
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, pickedColor),
          child: const Text('Seleccionar'),
        ),
      ],
    );
  }
}
