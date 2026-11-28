import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

enum MeasurementUnit { meters, feet }

enum CaptureQuality { high, low }

/// Estado local das preferências. Pode ser substituído por armazenamento
/// persistente sem alterar os widgets da tela.
class SettingsController extends ChangeNotifier {
  MeasurementUnit unit = MeasurementUnit.meters;
  CaptureQuality quality = CaptureQuality.high;
  bool autoSave = true;
  bool notifications = true;

  void setUnit(MeasurementUnit value) {
    unit = value;
    notifyListeners();
  }

  void setQuality(CaptureQuality value) {
    quality = value;
    notifyListeners();
  }

  void setAutoSave(bool value) {
    autoSave = value;
    notifyListeners();
  }

  void setNotifications(bool value) {
    notifications = value;
    notifyListeners();
  }
}

class SettingsPage extends StatefulWidget {
  final VoidCallback? onCreate;
  final VoidCallback? onSignOut;

  const SettingsPage({super.key, this.onCreate, this.onSignOut});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final SettingsController _settings = SettingsController();

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  void _comingSoon(String title) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$title: em breve!')),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do SmartFloor?'),
        content: const Text('Você poderá entrar novamente quando quiser.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sair')),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      if (widget.onSignOut != null) {
        widget.onSignOut!();
      } else {
        _comingSoon('Encerrar sessão');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: const Color(0xFFF1F6F2),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(children: [
              _SettingsHeader(onCreate: widget.onCreate),
              Expanded(
                  child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    width > 560 ? 24 : 16, 18, width > 560 ? 24 : 16, 16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Configurações',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF202422))),
                      const SizedBox(height: 4),
                      const Text(
                          'Ajuste como o app captura e salva seus ambientes',
                          style: TextStyle(color: Color(0xFF626B66))),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24)),
                        child: AnimatedBuilder(
                            animation: _settings,
                            builder: (context, _) => Column(children: [
                                  _SegmentSetting(
                                      title: 'Unidade de medida',
                                      value: _settings.unit ==
                                              MeasurementUnit.meters
                                          ? 'Metros (m)'
                                          : 'Pés (ft)',
                                      options: const ['Metros', 'Pés'],
                                      selectedIndex: _settings.unit.index,
                                      onChanged: (i) => _settings
                                          .setUnit(MeasurementUnit.values[i])),
                                  const SizedBox(height: 8),
                                  _SegmentSetting(
                                      title: 'Qualidade de captura',
                                      value: _settings.quality ==
                                              CaptureQuality.high
                                          ? 'Alta (HD)'
                                          : 'Baixa',
                                      options: const ['Alta', 'Baixa'],
                                      selectedIndex: _settings.quality.index,
                                      onChanged: (i) => _settings.setQuality(
                                          CaptureQuality.values[i])),
                                  const SizedBox(height: 8),
                                  _SwitchSetting(
                                      title: 'Salvamento automático',
                                      subtitle: _settings.autoSave
                                          ? 'Ativado'
                                          : 'Desativado',
                                      value: _settings.autoSave,
                                      onChanged: _settings.setAutoSave),
                                  const SizedBox(height: 8),
                                  _SwitchSetting(
                                      title: 'Notificações',
                                      subtitle: 'Push e alertas',
                                      value: _settings.notifications,
                                      onChanged: _settings.setNotifications),
                                  const SizedBox(height: 8),
                                  _NavigationSetting(
                                      title: 'Privacidade e permissões',
                                      subtitle: 'Ajustar acesso e dados',
                                      onTap: () => _comingSoon(
                                          'Privacidade e permissões')),
                                  const SizedBox(height: 8),
                                  _NavigationSetting(
                                      title: 'Ajuda',
                                      subtitle: 'Central de ajuda e suporte',
                                      onTap: () =>
                                          _comingSoon('Ajuda e suporte')),
                                  const SizedBox(height: 8),
                                  _NavigationSetting(
                                      title: 'Sobre o aplicativo',
                                      subtitle: 'Versão 1.0.0 • Políticas',
                                      onTap: () =>
                                          _comingSoon('Sobre o aplicativo')),
                                ])),
                      ),
                    ]),
              )),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    width > 560 ? 24 : 16, 12, width > 560 ? 24 : 16, 16),
                child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _confirmSignOut,
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFC51B1B),
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder()),
                      child: const Text('Sair',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    )),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  final VoidCallback? onCreate;
  const _SettingsHeader({this.onCreate});

  @override
  Widget build(BuildContext context) => Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE4EAE5)))),
        child: Row(children: [
          IconButton.filledTonal(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF1F6F2),
                  foregroundColor: const Color(0xFF202422))),
          const SizedBox(width: 8),
          Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: const Color(0xFFEAF3EC),
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.home_work_outlined,
                  color: AppColors.primary)),
          const SizedBox(width: 10),
          const Expanded(
              child: Text('SmartFloor',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
          IconButton(
              onPressed: onCreate ?? () {},
              icon: const Icon(Icons.add, color: Colors.white),
              style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF168247),
                  fixedSize: const Size(48, 48))),
        ]),
      );
}

class _SegmentSetting extends StatelessWidget {
  final String title, value;
  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  const _SegmentSetting(
      {required this.title,
      required this.value,
      required this.options,
      required this.selectedIndex,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
        decoration: BoxDecoration(
            color: const Color(0xFFF2F6F3),
            border: Border.all(color: const Color(0xFFE4EBE5)),
            borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          Row(children: [
            Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(value,
                style: const TextStyle(
                    color: Color(0xFF59615C), fontWeight: FontWeight.w600))
          ]),
          const SizedBox(height: 11),
          Container(
            height: 48,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF168247)),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              children: List.generate(
                options.length,
                (i) => Expanded(
                  child: GestureDetector(
                    onTap: () => onChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selectedIndex == i
                            ? const Color(0xFF168247)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Text(
                        options[i],
                        style: TextStyle(
                          color: selectedIndex == i
                              ? Colors.white
                              : const Color(0xFF59615C),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
}

class _SwitchSetting extends StatelessWidget {
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchSetting(
      {required this.title,
      required this.subtitle,
      required this.value,
      required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(15, 12, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F6F3),
          border: Border.all(color: const Color(0xFFE4EBE5)),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF626B66),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              activeThumbColor: Colors.white,
              activeTrackColor: const Color(0xFF168247),
              onChanged: onChanged,
            ),
          ],
        ),
      );
}

class _NavigationSetting extends StatelessWidget {
  final String title, subtitle;
  final VoidCallback onTap;
  const _NavigationSetting(
      {required this.title, required this.subtitle, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
      color: const Color(0xFFF2F6F3),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFFE4EBE5))),
      child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
              padding: const EdgeInsets.fromLTRB(15, 14, 12, 14),
              child: Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: const TextStyle(
                              color: Color(0xFF626B66), fontSize: 13))
                    ])),
                const Icon(Icons.chevron_right,
                    size: 26, color: Color(0xFF626B66))
              ]))));
}
