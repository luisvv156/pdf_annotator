import 'package:flutter/material.dart';
import '../models/libro.dart';

class GridItem extends StatelessWidget {
  final Libro libro;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onFavorite;

  const GridItem({
    super.key,
    required this.libro,
    required this.onTap,
    required this.onLongPress,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final progress = libro.totalPaginas > 0
        ? (libro.paginaActual / libro.totalPaginas).clamp(0, 1).toDouble()
        : 0.0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.35),
                width: double.infinity,
                child: _buildCover(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    libro.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(progress * 100).round()}%',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _buildInfoRow(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCover(BuildContext context) {
    return Stack(
      children: [
        if (libro.portada != null)
          Image.memory(
            libro.portada!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: 160,
            cacheHeight: 220,
            errorBuilder: (_, __, ___) => Center(
              child: Icon(
                Icons.picture_as_pdf,
                size: 50,
                color: Colors.grey[500],
              ),
            ),
          )
        else
          Center(
            child: Icon(
              Icons.picture_as_pdf,
              size: 50,
              color: Colors.grey[500],
            ),
          ),
        Positioned(
          top: 6,
          right: 6,
          child: GestureDetector(
            onTap: onFavorite,
            child: CircleAvatar(
              radius: 14,
              backgroundColor:
                  Theme.of(context).colorScheme.surface.withValues(alpha: 0.8),
              child: Icon(
                libro.favorito ? Icons.star : Icons.star_border,
                size: 16,
                color: libro.favorito
                    ? const Color(0xFFF59E0B)
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.description_outlined,
            size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          '${libro.totalPaginas} pág.',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );
  }
}
