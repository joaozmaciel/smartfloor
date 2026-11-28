import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Saudação com ilustração arquitetônica, ajustada ao espaço disponível.
class GreetingCard extends StatelessWidget {
  final String userName;

  const GreetingCard({super.key, required this.userName});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = userName.trim().isEmpty ? 'João Gabriel' : userName.trim();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE6EEE7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 390;
          final illustrationWidth = compact ? 92.0 : 150.0;

          return Padding(
            padding: EdgeInsets.fromLTRB(compact ? 18 : 24, 20, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Olá, $name!',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineSmall?.copyWith(
                          fontSize: compact ? 22 : 27,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF20352A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Transforme suas ideias em plantas reais.',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          height: 1.4,
                          fontSize: compact ? 13 : 15,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: illustrationWidth,
                  height: compact ? 108 : 132,
                  child: const CustomPaint(painter: _ArchitecturePainter()),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ArchitecturePainter extends CustomPainter {
  const _ArchitecturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 150;
    canvas.save();
    canvas.scale(scale, scale);

    final pale = Paint()..color = const Color(0xFFEAF4EA);
    final green = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final softGreen = Paint()
      ..color = const Color(0xFF91B59A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawCircle(const Offset(79, 65), 54, pale);

    final house = Path()
      ..moveTo(28, 66)
      ..lineTo(67, 34)
      ..lineTo(106, 66)
      ..moveTo(37, 61)
      ..lineTo(37, 100)
      ..lineTo(96, 100)
      ..lineTo(96, 61)
      ..moveTo(61, 100)
      ..lineTo(61, 76)
      ..quadraticBezierTo(66, 69, 72, 76)
      ..lineTo(72, 100)
      ..moveTo(45, 72)
      ..lineTo(54, 72)
      ..lineTo(54, 82)
      ..lineTo(45, 82)
      ..close();
    canvas.drawPath(house, green);

    final plan = Path()
      ..moveTo(80, 83)
      ..lineTo(124, 83)
      ..lineTo(124, 112)
      ..lineTo(80, 112)
      ..close()
      ..moveTo(80, 97)
      ..lineTo(101, 97)
      ..lineTo(101, 112)
      ..moveTo(101, 83)
      ..lineTo(101, 96)
      ..moveTo(101, 96)
      ..lineTo(124, 96);
    canvas.drawPath(plan, softGreen);

    canvas.drawCircle(
      const Offset(119, 42),
      3,
      Paint()..color = AppColors.primary,
    );
    canvas.drawCircle(
      const Offset(29, 113),
      2.5,
      Paint()..color = const Color(0xFF91B59A),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArchitecturePainter oldDelegate) => false;
}
