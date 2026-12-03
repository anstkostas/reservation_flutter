/// Widget tests for [RestaurantCard] — sections line up across a grid row.
///
/// Oracle: the root to-do list's issue "card contents don't line up across a
/// grid row" — every card in a row is the same height and the bottom button
/// sits at the same height in each, whatever the description's line count.
/// Cell height 362 matches the restaurant grid's fixed `mainAxisExtent`.
///
/// Not yet covered: image placeholder / error states, tap → onTap.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/widgets/restaurants/restaurant_card.dart';

const double _cellHeight = 362;
const double _cellWidth = 300;

RestaurantModel _restaurant(String id, String description) => RestaurantModel(
  id: id,
  name: 'Restaurant $id',
  description: description,
  address: '1 Test Street',
  phone: '0000000000',
  capacity: 40,
  // Empty URL: the card shows its error placeholder, no network in tests.
  logoUrl: '',
  coverImageUrl: '',
);

/// Two cards side by side in equal fixed-size cells, like one grid row.
Widget _gridRow(List<RestaurantModel> restaurants) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final restaurant in restaurants)
            SizedBox(
              width: _cellWidth,
              height: _cellHeight,
              child: RestaurantCard(restaurant: restaurant, onTap: () {}),
            ),
        ],
      ),
    ),
  );
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('buttons and capacity lines share a height across a row when '
      'descriptions wrap differently', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _gridRow([
        _restaurant('short', 'One line.'),
        _restaurant(
          'long',
          'A description long enough to wrap onto a second line in a 300 px '
              'wide card, and then some more words to be sure it wraps.',
        ),
      ]),
    );
    await tester.pump();

    final buttons = find.text(l10n.restaurantCardViewButton);
    expect(buttons, findsNWidgets(2));
    expect(
      tester.getTopLeft(buttons.at(0)).dy,
      tester.getTopLeft(buttons.at(1)).dy,
    );

    final capacities = find.text(l10n.restaurantCardCapacity(40));
    expect(capacities, findsNWidgets(2));
    expect(
      tester.getTopLeft(capacities.at(0)).dy,
      tester.getTopLeft(capacities.at(1)).dy,
    );
  });
}
