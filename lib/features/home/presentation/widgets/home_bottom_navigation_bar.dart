import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Navegação inferior com uma faixa ondulada suave acima dela.
class HomeBottomNavigationBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  const HomeBottomNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 92,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _NavigationWavePainter()),
            ),
            NavigationBar(
              height: 80,
              backgroundColor: Colors.transparent,
              selectedIndex: selectedIndex,
              onDestinationSelected: onDestinationSelected,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home, color: AppColors.primary),
                  label: 'Início',
                ),
                NavigationDestination(
                  icon: Icon(Icons.description_outlined),
                  selectedIcon: Icon(
                    Icons.description,
                    color: AppColors.primary,
                  ),
                  label: 'Projetos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person, color: AppColors.primary),
                  label: 'Perfil',
                ),
                NavigationDestination(
                  icon: Icon(Icons.apps_outlined),
                  selectedIcon: Icon(Icons.apps, color: AppColors.primary),
                  label: 'Mais',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavigationWavePainter extends CustomPainter {
  const _NavigationWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final band = Path()
      ..moveTo(0, 20)
      ..cubicTo(size.width * .22, 8, size.width * .37, 29, size.width * .58, 19)
      ..cubicTo(size.width * .78, 8, size.width * .88, 16, size.width, 9)
      ..lineTo(size.width, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(
      band,
      Paint()..color = AppColors.highlight.withValues(alpha: .72),
    );
  }

  @override
  bool shouldRepaint(covariant _NavigationWavePainter oldDelegate) => false;
}
