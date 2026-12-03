import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';

/// A card displaying a restaurant's logo, name, description, and capacity.
///
/// Used in [RestaurantListScreen]'s responsive grid. Tap navigates to the
/// detail screen via [onTap]. Expects a bounded height (the grid cell): the
/// capacity line and button are pinned to the bottom, so they line up across
/// a row whatever the description's length.
class RestaurantCard extends StatelessWidget {
  const RestaurantCard({
    super.key,
    required this.restaurant,
    required this.onTap,
  });

  final RestaurantModel restaurant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 192,
            child: CachedNetworkImage(
              imageUrl: restaurant.logoUrl,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (context, url) => const ColoredBox(
                color: Colors.black12,
                child: Center(child: CircularProgressIndicator()),
              ),
              errorWidget: (context, url, error) => const ColoredBox(
                color: Colors.black12,
                child: Center(child: Icon(Icons.restaurant, size: 40)),
              ),
            ),
          ),
          // Fills the rest of the grid cell, and the Spacer pushes capacity +
          // button to its bottom: a 1-line description must not lift them
          // above the ones in a neighbouring card with a 2-line description.
          // Needs a bounded height — the grid's fixed mainAxisExtent.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    restaurant.name,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    restaurant.description,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Spacer(),
                  Text(
                    l10n.restaurantCardCapacity(restaurant.capacity),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onTap,
                      child: Text(l10n.restaurantCardViewButton),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
