import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:send_to_linkwarden/state/dark_mode_notifier.dart';
import 'package:send_to_linkwarden/util/extension_helper.dart';
import 'package:send_to_linkwarden/view/add_collection_view.dart';
import 'package:send_to_linkwarden/view/add_edit_user_instance_view.dart';
import 'package:send_to_linkwarden/view/manage_user_instances_view.dart';
import 'package:send_to_linkwarden/view/select_tags_view.dart';
import 'package:send_to_linkwarden/view/add_link_view.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

void main() {
  runApp(const SendToLinkwardenApp());
}

class SendToLinkwardenApp extends StatefulWidget {
  const SendToLinkwardenApp({super.key});

  @override
  State<SendToLinkwardenApp> createState() => _SendToLinkwardenAppState();
}

class _SendToLinkwardenAppState extends State<SendToLinkwardenApp> {
  StreamSubscription? _intentSub;
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    unawaited(loadDarkMode());
    if (kIsWeb) {
      getCurrentTabUrl().then((value) {
        if (value != null) {
          navigatorKey.currentState?.pushNamed(
            "link/new",
            arguments: AddLinkViewArguments(link: value),
          );
        }
      });
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      // Listen to media sharing coming from outside the app while the app is in the memory.
      _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen(
        (value) async {
          for (SharedMediaFile sharedMediaFile in value) {
            await navigatorKey.currentState?.pushNamed(
              "link/new",
              arguments: AddLinkViewArguments(
                name: "",
                description: sharedMediaFile.message,
                link: sharedMediaFile.path,
              ),
            );
          }
        },
        onError: (err) {
          if (navigatorKey.currentContext != null &&
              navigatorKey.currentContext!.mounted) {
            ScaffoldMessenger.of(navigatorKey.currentContext!)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Failed to receive shared link. Please try again.',
                  ),
                ),
              );
          }
        },
      );

      // Get the media sharing coming from outside the app while the app is closed.
      unawaited(
        ReceiveSharingIntent.instance.getInitialMedia().then((value) async {
          for (SharedMediaFile sharedMediaFile in value) {
            await navigatorKey.currentState?.pushNamed(
              "link/new",
              arguments: AddLinkViewArguments(
                name: "",
                description: sharedMediaFile.message,
                link: sharedMediaFile.path,
              ),
            );
          }
          // Tell the library that we are done processing the intent.
          await ReceiveSharingIntent.instance.reset();
        }),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_intentSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: darkModeNotifier,
      builder:
          (BuildContext context, ThemeMode currentThemeMode, Widget? child) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'Send To Linkwarden',
              themeMode: currentThemeMode,
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
                useMaterial3: true,
              ),
              navigatorKey: navigatorKey,
              darkTheme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: Colors.indigo,
                  brightness: Brightness.dark,
                ),
                useMaterial3: true,
              ),
              routes: {
                "/": (BuildContext context) => const AddLinkView(),
                "link/new": (BuildContext context) => AddLinkView(
                  arguments:
                      ModalRoute.of(context)?.settings.arguments
                          as AddLinkViewArguments?,
                ),
                "tags/select": (BuildContext context) => SelectTagsView(
                  arguments:
                      ModalRoute.of(context)?.settings.arguments
                          as SelectTagsViewArguments?,
                ),
                "collection/new": (BuildContext context) => AddCollectionView(
                  arguments:
                      ModalRoute.of(context)?.settings.arguments
                          as AddCollectionViewArguments?,
                ),
                "userInstance/newEdit": (BuildContext context) =>
                    AddEditUserInstanceView(
                      arguments:
                          ModalRoute.of(context)?.settings.arguments
                              as AddEditUserInstanceViewArguments?,
                    ),
                "userInstance/manage": (BuildContext context) =>
                    const ManageUserInstancesView(),
              },
            );
          },
    );
  }
}
