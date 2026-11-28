import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/project.dart';
import 'project_card.dart';

/// Cabeçalho e estados da seção de projetos da tela inicial.
class HomeProjectsSection extends StatelessWidget {
  final List<Project> projects;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onViewAll;
  final VoidCallback onRetry;
  final VoidCallback onCreateProject;
  final ValueChanged<Project> onProjectTap;
  final ValueChanged<Project> onProjectLongPress;

  const HomeProjectsSection({
    super.key,
    required this.projects,
    required this.isLoading,
    required this.hasError,
    required this.onViewAll,
    required this.onRetry,
    required this.onCreateProject,
    required this.onProjectTap,
    required this.onProjectLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Meus projetos',
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF20352A),
                ),
              ),
            ),
            TextButton(
              onPressed: onViewAll,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ver todos',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: CircularProgressIndicator(),
            ),
          )
        else if (hasError)
          _SectionMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Não foi possível carregar seus projetos.',
            actionLabel: 'Tentar novamente',
            onAction: onRetry,
          )
        else if (projects.isEmpty)
          _SectionMessage(
            icon: Icons.home_work_outlined,
            title: 'Você ainda não tem projetos.',
            subtitle: 'Crie seu primeiro ambiente para vê-lo aparecer aqui.',
            actionLabel: 'Criar projeto',
            onAction: onCreateProject,
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 720 ? 2 : 1;
              final itemWidth = columns == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 14) / 2;

              return Wrap(
                spacing: 14,
                runSpacing: 12,
                children: [
                  for (final project in projects)
                    SizedBox(
                      width: itemWidth,
                      child: ProjectCard(
                        project: project,
                        onTap: () => onProjectTap(project),
                        onLongPress: () => onProjectLongPress(project),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _SectionMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionMessage({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EEE9)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: AppColors.primary),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.add_rounded),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
