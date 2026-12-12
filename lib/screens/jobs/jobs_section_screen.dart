import 'package:flutter/material.dart';
import '../application/my_applications_screen.dart';
import '../application/my_offers_screen.dart';
import 'opportunities_screen.dart';

class JobsSectionScreen extends StatefulWidget {
  final int initialTabIndex;

  const JobsSectionScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<JobsSectionScreen> createState() => _JobsSectionScreenState();
}

class _JobsSectionScreenState extends State<JobsSectionScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTabIndex,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jobs'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(icon: Icon(Icons.business_center_rounded, size: 20), text: 'Drives'),
            Tab(icon: Icon(Icons.assignment_turned_in_rounded, size: 20), text: 'Applications'),
            Tab(icon: Icon(Icons.workspace_premium_rounded, size: 20), text: 'Offers'),
            Tab(icon: Icon(Icons.recommend_rounded, size: 20), text: 'Matched'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          OpportunitiesScreen(embedInTab: true, initialFilterMode: 'all'),
          MyApplicationsScreen(embedInTab: true),
          MyOffersScreen(embedInTab: true),
          OpportunitiesScreen(embedInTab: true, initialFilterMode: 'matched'),
        ],
      ),
    );
  }
}
