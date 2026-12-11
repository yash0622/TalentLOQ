import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/controllers/paging_controller.dart';
import 'package:talentloq/widgets/paginated_list_view.dart';
import 'package:talentloq/widgets/skeleton_widgets.dart';

void main() {
  group('PaginatedListView Widget Tests', () {
    testWidgets('shows skeleton on load and cross-fades to items cleanly', (tester) async {
      final completer = Completer<PaginatedResponse<String>>();
      final controller = PagingController<String>(
        fetchPage: (_, _) => completer.future,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaginatedListView<String>(
              controller: controller,
              itemKey: (s) => ValueKey(s),
              itemBuilder: (_, item, _) => Text(item),
            ),
          ),
        ),
      );

      expect(find.byType(ApplicantRowSkeleton), findsWidgets);

      completer.complete(
        PaginatedResponse<String>(
          items: ['Drive Alpha', 'Drive Beta'],
          page: 1,
          limit: 20,
          totalCount: 2,
          hasMore: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Drive Alpha'), findsOneWidget);
      expect(find.text('Drive Beta'), findsOneWidget);
    });

    testWidgets('renders error state with retry and transitions cleanly under disableAnimations', (tester) async {
      var fail = true;
      final controller = PagingController<String>(
        fetchPage: (_, _) async {
          if (fail) throw Exception('network timeout');
          return PaginatedResponse<String>(
            items: ['Recovered Item'],
            page: 1,
            limit: 20,
            totalCount: 1,
            hasMore: false,
          );
        },
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: PaginatedListView<String>(
                controller: controller,
                itemKey: (s) => ValueKey(s),
                itemBuilder: (_, item, _) => Text(item),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Failed to load items'), findsOneWidget);
      fail = false;

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Recovered Item'), findsOneWidget);
    });
  });
}
