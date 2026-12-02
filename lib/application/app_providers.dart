import 'package:curalink/features/appointments/ui/providers/video_call_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
class AppProviders extends StatelessWidget {
  final Widget child;

  const AppProviders({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context)=>VideoCallProvider()),
      ],
      child: child,
    );
  }
}