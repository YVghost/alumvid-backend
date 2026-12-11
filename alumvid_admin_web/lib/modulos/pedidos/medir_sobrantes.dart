import 'package:flutter/material.dart';

Future<List<Map<String, dynamic>>?> medirSobrantes(
  BuildContext context,
  List<dynamic> cuts,
) {
  final form = GlobalKey<FormState>();
  final extents = [for (final _ in cuts) TextEditingController()],
      heights = [for (final _ in cuts) TextEditingController()];
  final noRemainder = [for (final _ in cuts) false];
  String? positive(String? v) =>
      (double.tryParse((v ?? '').replaceAll(',', '.')) ?? 0) > 0
      ? null
      : 'Registra la medida real';
  return showDialog<List<Map<String, dynamic>>>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Medicion de sobrantes'),
        content: SizedBox(
          width: 520,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Mide el material despues de cada corte. Si una medida no coincide, revisa el corte antes de confirmar; no se descarta material automaticamente.',
                  ),
                  for (int i = 0; i < cuts.length; i++)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            Text('${cuts[i]['productName']} - corte ${i + 1}'),
                            Text(
                              'Restante previsto: ${cuts[i]['expectedExtent']} ${cuts[i]['kind'] == 'ALUMINIO' ? 'm' : 'cm de ancho'}',
                            ),
                            if (num.parse('${cuts[i]['expectedExtent']}') == 0)
                              CheckboxListTile(
                                title: const Text(
                                  'Confirmo que no queda sobrante',
                                ),
                                value: noRemainder[i],
                                onChanged: (v) =>
                                    set(() => noRemainder[i] = v ?? false),
                              )
                            else ...[
                              TextFormField(
                                controller: extents[i],
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: cuts[i]['kind'] == 'ALUMINIO'
                                      ? 'Largo medido (m)'
                                      : 'Ancho medido (cm)',
                                ),
                                validator: positive,
                              ),
                              if (cuts[i]['kind'] == 'VIDRIO')
                                TextFormField(
                                  controller: heights[i],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    labelText: 'Alto medido (cm)',
                                  ),
                                  validator: positive,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Volver sin confirmar'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              for (int i = 0; i < cuts.length; i++) {
                if (num.parse('${cuts[i]['expectedExtent']}') == 0 &&
                    !noRemainder[i]) {
                  return;
                }
              }
              Navigator.pop(ctx, [
                for (int i = 0; i < cuts.length; i++)
                  {
                    'allocationId': cuts[i]['allocationId'],
                    'noRemainder': noRemainder[i],
                    if (!noRemainder[i])
                      'extent': double.parse(
                        extents[i].text.replaceAll(',', '.'),
                      ),
                    if (!noRemainder[i] && cuts[i]['kind'] == 'VIDRIO')
                      'heightCm': double.parse(
                        heights[i].text.replaceAll(',', '.'),
                      ),
                  },
              ]);
            },
            child: const Text('Confirmar medidas y preparar'),
          ),
        ],
      ),
    ),
  );
}
