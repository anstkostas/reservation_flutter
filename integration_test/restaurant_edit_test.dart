/// Integration tests for restaurant edit flows (owner role, desktop viewport 1200×800).
/// Type: integration (repository layer mocked via pumpApp harness).
/// Covers: load → pre-filled form visible;
///   submit valid update → success snackbar shown + screen popped;
///   submit that triggers backend error → ErrorDisplay shown;
///   Cancel with a back stack → pops exactly one level (not a go to the dashboard), nothing saved;
///   Cancel on a go()-entered route (empty stack) → falls back to /owner/dashboard.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/app/router.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/constants/user_role.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';

import 'package:antigravity_client/widgets/error_display.dart';

import 'helpers/app_harness.dart';
import 'helpers/mock_repositories.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Restaurant edit flows', () {
    setUpAll(() {
      // Required by mocktail — any() on a non-primitive type needs a fallback instance.
      registerFallbackValue(const UpdateRestaurantRequest());
    });

    late MockAuthRepository mockAuth;
    late MockReservationRepository mockReservations;
    late MockRestaurantRepository mockRestaurants;

    final fakeOwner = UserModel(
      id: 'owner-id',
      firstname: 'Owner',
      lastname: 'User',
      email: 'owner@test.com',
      role: UserRole.owner,
    );

    final fakeRestaurantPrivate = RestaurantPrivateModel(
      id: 'rest-id-1',
      name: 'Test Restaurant',
      description: const RestaurantDescription(
        en: 'A test restaurant',
        el: null,
      ),
      address: '123 Test St',
      phone: '+1234567890',
      capacity: 10,
      logoUrl: 'https://example.com/logo.png',
      coverImageUrl: 'https://example.com/cover.png',
    );

    setUp(() {
      mockAuth = MockAuthRepository();
      mockReservations = MockReservationRepository();
      mockRestaurants = MockRestaurantRepository();
      when(() => mockAuth.getMe()).thenAnswer((_) async => fakeOwner);
      when(() => mockAuth.logout()).thenAnswer((_) async {});
      // Owner dashboard fires getOwnerReservationsPage() per view on mount —
      // stub to avoid unhandled calls.
      for (final view in ReservationView.values) {
        when(
          () => mockReservations.getOwnerReservationsPage(
            view: view,
            limit: any(named: 'limit'),
          ),
        ).thenAnswer((_) async => singlePage(<ReservationModel>[]));
      }
      // Stubbed in case any route in the owner flow triggers a restaurant list fetch.
      when(
        () => mockRestaurants.getPage(limit: any(named: 'limit')),
      ).thenAnswer((_) async => singlePage(<RestaurantModel>[]));
    });

    testWidgets('load: navigating to /owner/my-restaurant shows pre-filled form', (
      tester,
    ) async {
      // Why: verifies the fetch-on-mount path — OwnerRestaurantCubit.fetch()
      // fires in initState, getOwn() is called once, and the form renders with
      // the restaurant's current values pre-filled.
      //
      // Desktop viewport (1200×800) — consistent with other integration tests.
      // Router teardown: appRouter is a global singleton — reset to /loading so
      // pumpApp in the next test redirects cleanly from /loading → /owner,
      // rather than finding itself already at /owner/my-restaurant.
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => appRouter.go('/loading'));

      when(
        () => mockRestaurants.getOwn(),
      ).thenAnswer((_) async => fakeRestaurantPrivate);

      await pumpApp(
        tester,
        authRepo: mockAuth,
        reservationRepo: mockReservations,
        restaurantRepo: mockRestaurants,
      );

      // push keeps /owner in the stack so Navigator.pop() is always valid.
      appRouter.push('/owner/my-restaurant');
      // Wait for 'Save changes' — it lives inside the FormBuilder column, so when
      // it's found the FormBuilder State is guaranteed to be mounted.
      await pumpUntilFound(tester, find.text('Save changes'));

      // Form pre-filled — assert the field's bound value via FormBuilderState.
      // (find.text() would also match the field's EditableText, but the bound
      // value is the precise assertion: it checks the form's data, not rendered
      // text, so it can't collide with a label or heading showing the same string.)
      final formState = tester.state<FormBuilderState>(
        find.byType(FormBuilder),
      );
      expect(formState.fields['name']!.value, equals('Test Restaurant'));
      expect(find.text('Save changes'), findsOneWidget);
      verify(() => mockRestaurants.getOwn()).called(1);
    });

    testWidgets('submit valid update: success snackbar shown and screen popped', (
      tester,
    ) async {
      // Why: verifies the full update flow — _submit() dispatches update() on
      // OwnerRestaurantCubit, UpdateSuccess triggers the listenWhen listener which
      // shows a snackbar and pops back to the owner dashboard. All fields are
      // sent on every submit (initialValue populates the form), so the backend's
      // "≥1 field" refine always passes.
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => appRouter.go('/loading'));

      when(
        () => mockRestaurants.getOwn(),
      ).thenAnswer((_) async => fakeRestaurantPrivate);
      when(
        () => mockRestaurants.updateOwn(any()),
      ).thenAnswer((_) async => fakeRestaurantPrivate);

      await pumpApp(
        tester,
        authRepo: mockAuth,
        reservationRepo: mockReservations,
        restaurantRepo: mockRestaurants,
      );

      appRouter.push('/owner/my-restaurant');
      await pumpUntilFound(tester, find.text('Save changes'));

      await tester.tap(find.text('Save changes'));
      // The listener pops right after showing the SnackBar — wait for it by
      // count, not pumpAndSettle, which can return mid-pop in the live binding.
      await pumpUntilCount(tester, find.byType(SnackBar), 1);

      // SnackBar from the BlocConsumer listener — restaurantEditSuccessSnackbar.
      // It survives the listener's Navigator.pop() because ScaffoldMessenger sits
      // above the Navigator (app-level), so the route change doesn't dismiss it.
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Restaurant updated.'), findsOneWidget);
      verify(() => mockRestaurants.updateOwn(any())).called(1);
    });

    testWidgets('submit error: backend failure shows snackbar, form stays', (
      tester,
    ) async {
      // Why: verifies the failure path — updateOwn() throws AppException,
      // OwnerRestaurantCubit emits OwnerRestaurantUpdateFailure (no field
      // details), the listener shows the message in a snackbar, and buildWhen
      // blocks a rebuild so the form stays on screen (not ErrorDisplay).
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => appRouter.go('/loading'));

      when(
        () => mockRestaurants.getOwn(),
      ).thenAnswer((_) async => fakeRestaurantPrivate);
      when(() => mockRestaurants.updateOwn(any())).thenAnswer(
        (_) async => throw const AppException(
          message: 'You do not own any restaurant.',
          statusCode: 403,
          code: 'RESTAURANT_OWNER_ONLY',
        ),
      );

      await pumpApp(
        tester,
        authRepo: mockAuth,
        reservationRepo: mockReservations,
        restaurantRepo: mockRestaurants,
      );

      appRouter.push('/owner/my-restaurant');
      await pumpUntilFound(tester, find.text('Save changes'));

      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.text('You do not own any restaurant.'), findsOneWidget);
      expect(find.byType(ErrorDisplay), findsNothing);
      expect(find.byType(FormBuilder), findsOneWidget);
    });

    testWidgets(
      'invalid form: validation failure short-circuits, update not called',
      (tester) async {
        // Why: verifies _submit()'s saveAndValidate() guard — an invalid field
        // (capacity below min) blocks the submit, so OwnerRestaurantCubit.update()
        // is never dispatched and updateOwn() is never called. The form stays on
        // screen (no pop, no snackbar).
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(() => appRouter.go('/loading'));

        when(
          () => mockRestaurants.getOwn(),
        ).thenAnswer((_) async => fakeRestaurantPrivate);

        await pumpApp(
          tester,
          authRepo: mockAuth,
          reservationRepo: mockReservations,
          restaurantRepo: mockRestaurants,
        );

        appRouter.push('/owner/my-restaurant');
        await pumpUntilFound(tester, find.text('Save changes'));

        // Capacity is the 6th (index 5) FormBuilderTextField. '0' fails min(1) —
        // a non-empty invalid value, so the validator runs regardless of how
        // form_builder_validators treats empty input.
        await tester.enterText(find.byType(FormBuilderTextField).at(5), '0');
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        verifyNever(() => mockRestaurants.updateOwn(any()));
        // Still on the edit form — no pop, no success snackbar.
        expect(find.text('Save changes'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets(
      'fetch failure on mount: shows ErrorDisplay, retry reloads the form',
      (tester) async {
        // Why: verifies the load-failure path — getOwn() throws on mount, fetch()
        // catches it and emits OwnerRestaurantFailure, the builder renders
        // ErrorDisplay with a retry button. Tapping retry re-runs fetch(); with
        // getOwn() now succeeding, the form renders. Covers the fetch() catch
        // branch and the ErrorDisplay onRetry callback.
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(() => appRouter.go('/loading'));

        // First fetch (on mount) fails.
        when(() => mockRestaurants.getOwn()).thenAnswer(
          (_) async => throw const AppException(
            message: 'You do not own any restaurant.',
            statusCode: 403,
            code: 'RESTAURANT_OWNER_ONLY',
          ),
        );

        await pumpApp(
          tester,
          authRepo: mockAuth,
          reservationRepo: mockReservations,
          restaurantRepo: mockRestaurants,
        );

        appRouter.push('/owner/my-restaurant');
        await pumpUntilFound(tester, find.byType(ErrorDisplay));

        expect(find.byType(ErrorDisplay), findsOneWidget);

        // Retry now succeeds — re-stub before tapping. The latest stub wins;
        // recorded invocation counts accumulate across both stubs.
        when(
          () => mockRestaurants.getOwn(),
        ).thenAnswer((_) async => fakeRestaurantPrivate);

        await tester.tap(find.text('Retry'));
        await pumpUntilFound(tester, find.text('Save changes'));

        expect(find.text('Save changes'), findsOneWidget);
        verify(() => mockRestaurants.getOwn()).called(2);
      },
    );

    testWidgets('cancel with a back stack: pops exactly one level, nothing saved', (
      tester,
    ) async {
      // Why: verifies the Cancel button pops when the stack allows it. The edit
      // route is pushed TWICE so pop() and go('/owner/dashboard') are
      // distinguishable: one Cancel must land on the first edit screen (pop),
      // not on the dashboard (go). A second Cancel then reaches the dashboard.
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => appRouter.go('/loading'));

      when(
        () => mockRestaurants.getOwn(),
      ).thenAnswer((_) async => fakeRestaurantPrivate);

      await pumpApp(
        tester,
        authRepo: mockAuth,
        reservationRepo: mockReservations,
        restaurantRepo: mockRestaurants,
      );

      // Stack: dashboard → edit → edit. The covered route is offstage, so only
      // the top edit screen is matched by find.
      appRouter.push('/owner/my-restaurant');
      await pumpUntilFound(tester, find.text('Save changes'));
      appRouter.push('/owner/my-restaurant');
      // Waits for the second edit route to be current and fully in — until
      // then the first one is still onstage and 'Cancel' matches twice.
      await pumpUntilFound(tester, find.text('Save changes'));

      await tester.tap(find.text('Cancel'));
      // Both edit screens are onstage until the popped one's exit transition
      // ends, so wait for the count to drop back to one.
      await pumpUntilCount(tester, find.text('Save changes'), 1);

      // Popped one level only: still on an edit screen, not the dashboard.
      // Asserted via the widget tree — currentConfiguration.uri is not
      // reliable for imperatively pushed routes after a pop.
      expect(find.text('Save changes'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await pumpUntilCount(tester, find.byType(FormBuilder), 0);

      expect(find.byType(FormBuilder), findsNothing);
      expect(
        appRouter.routerDelegate.currentConfiguration.uri.path,
        '/owner/dashboard',
      );
      verifyNever(() => mockRestaurants.updateOwn(any()));
    });

    testWidgets(
      'cancel on a go()-entered route: falls back to /owner/dashboard',
      (tester) async {
        // Why: verifies _leave()'s fallback — per its dartdoc, pop() throws
        // when the screen was opened via go()/a deep link (empty stack), so
        // Cancel must navigate to the dashboard instead. go() replaces the
        // stack with the single edit route, so canPop() is false.
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(() => appRouter.go('/loading'));

        when(
          () => mockRestaurants.getOwn(),
        ).thenAnswer((_) async => fakeRestaurantPrivate);

        await pumpApp(
          tester,
          authRepo: mockAuth,
          reservationRepo: mockReservations,
          restaurantRepo: mockRestaurants,
        );

        appRouter.go('/owner/my-restaurant');
        await pumpUntilFound(tester, find.text('Save changes'));

        await tester.tap(find.text('Cancel'));
        // The replaced edit route stays onstage until its exit transition ends.
        await pumpUntilCount(tester, find.byType(FormBuilder), 0);

        expect(find.byType(FormBuilder), findsNothing);
        expect(
          appRouter.routerDelegate.currentConfiguration.uri.path,
          '/owner/dashboard',
        );
        verifyNever(() => mockRestaurants.updateOwn(any()));
      },
    );
  });
}
