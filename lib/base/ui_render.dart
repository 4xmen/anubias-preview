import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:gui/base/fake_statusbar.dart';
import 'package:gui/base/image_render.dart';
import 'package:gui/base/parsers.dart';
import 'package:gui/editor/context_menu.dart';
import 'package:gui/main.dart';

class LiveNode extends ChangeNotifier {
  final String hash;
  final String type;
  Map<String, dynamic> props;
  List<String> childrenHashes;

  LiveNode({
    required this.hash,
    required this.type,
    required this.props,
    this.childrenHashes = const [],
  });

  // ---------------------------------------------------------------
  // Factory: Create LiveNode from parsed JSON Map and insert into NodeStore
  // ---------------------------------------------------------------
  static LiveNode fromJson(Map<String, dynamic> json) {
    final String hash = json['hash']?.toString() ?? '';
    final String type = json['type']?.toString() ?? 'unknown';

    // Everything except "type", "hash" and "validator" goes into props
    final Map<String, dynamic> props = {};
    json.forEach((key, value) {
      if (key != 'type' && key != 'hash' && key != 'validator') {
        props[key] = value;
      }
    });

    // Optional: extract children hashes if present
    List<String> children = [];
    if (props.containsKey('children') && props['children'] is List) {
      children = (props['children'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty && e != 'null')
          .toList();
      // We keep the original "children" inside props too (optional)
    }

    final node = LiveNode(
      hash: hash,
      type: type,
      props: props,
      childrenHashes: children,
    );

    // Automatically register in NodeStore
    nodeStore.put(node);

    return node;
  }

  // ---------------------------------------------------------------
  // UpdateForce Data
  // ---------------------------------------------------------------
  void updateForce() {
    notifyListeners();
  }

  // ---------------------------------------------------------------
  // Update a single property (used by PATCH)
  // ---------------------------------------------------------------
  // sample
  // nodeStore.updateProp(
  //   'fff1ca21-84ed-2f0c-a77f-d4edd0eb74fd',
  //   'fontSize',
  //   30,
  // );
  void updateProp(String key, dynamic value) {
    if (props[key] == value) return; // no change → no notify
    props[key] = value;
    notifyListeners();
  }

  // ---------------------------------------------------------------
  // Replace multiple properties at once
  // ---------------------------------------------------------------
  void updateProps(Map<String, dynamic> newProps) {
    props.addAll(newProps);
    notifyListeners();
  }

  // ---------------------------------------------------------------
  // Optional helper
  // ---------------------------------------------------------------
  T? getProp<T>(String key) {
    final value = props[key];
    if (value is T) return value;
    return null;
  }

  @override
  String toString() => 'LiveNode(hash: $hash, type: $type)';
}

// store all ui live nodes by hash
class NodeStore {
  final Map<String, LiveNode> _nodes = {};

  LiveNode? get(String hash) => _nodes[hash];

  void put(LiveNode node) {
    _nodes[node.hash] = node;
  }

  void clear() {
    _nodes.clear();
  }

  // update prop of hash
  void updateProp(String hash, String prop, dynamic value) {
    final node = _nodes[hash];
    if (node != null) {
      node.updateProp(prop, value);
    }
  }

  String getKeys() {
    return _nodes.keys.toList().toString();
  }
}

final nodeStore = NodeStore(); // global singleton of node store

Widget renderNode(String hash) {
  final node = nodeStore.get(hash);
  if (node == null) return const SizedBox.shrink();

  switch (node.type) {
    case 'text':
      return RemoteText(hash: hash);

    // case 'column':
    //   return RemoteColumn(hash: hash);
    //
    // case 'page':
    //   return RemoteScaffold(hash: hash);
    //
    case 'appbar':
      return RemoteAppBar(hash: hash);
    case 'image':
      return RemoteImage(hash: hash);
    case 'icon':
      return RemoteIcon(hash: hash);
    case 'preloader':
      return RemotePreloader(hash: hash);
    case 'button':
      return RemoteButton(hash: hash);
    case 'circle_button':
      return RemoteCircleButton(hash: hash);

    // ...
    default:
      return Text('Unknown type: ${node.type}');
  }
}

// ---------------------------------------------------------------
// RemoteText Widget
// ---------------------------------------------------------------
class RemoteText extends StatelessWidget {
  final String hash;

  const RemoteText({super.key, required this.hash});

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);
    if (node == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        int? maxLines = (props['maxLine'] is num)
            ? (props['maxLine'] as num).toInt()
            : int.tryParse(props['maxLine']?.toString() ?? '');

        // visible handling with Opacity (cleaner than Visibility in many cases)
        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        final textWidget = Text(
          props['text']?.toString() ?? '',
          textAlign: parseTextAlign(props['align']?.toString()),
          maxLines: (maxLines == null || maxLines <= 0) ? null : maxLines,
          overflow: parseTextOverflow(props['overflow']?.toString()),
          softWrap: props['softWrap'] != false && props['softWrap'] != 'false',
          style: TextStyle(
            fontSize: (props['fontSize'] as num?)?.toDouble() ?? 14.0,
            height: (props['height'] as num?)?.toDouble(),
            color: parseColor(props['color']?.toString()),
            fontWeight: parseFontWeight(props['weight']?.toString()),
          ),
        );

        // print(textWidget);
        // Opacity keeps the widget in the tree but does not paint / layout it
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            selectMe(hash);
          },
          // Triggered when the user right-clicks.
          onSecondaryTapUp: (details) {
            showContextMenu(
              context: context,

              // The exact mouse position.
              position: details.globalPosition,

              // Pass the component identity.
              hash: hash,

              // Pass the common action handlers.
              onProp: selectMe,
              onDelete: deleteMe,
              onDuplicate: duplicateMe,

              // This will be null for Text/Icon/etc.
              onSort: null,
            );
          },
          child: Opacity(opacity: isVisible ? 1.0 : .25, child: textWidget),
        );
      },
    );
  }
}

// ---------------------------------------------------------------
// RemoteAppBar Widget
// ---------------------------------------------------------------
class RemoteAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String hash;

  const RemoteAppBar({super.key, required this.hash});

  @override
  Size get preferredSize => Size.fromHeight(
    hasSafeArea ? 44 + kToolbarHeight : kToolbarHeight,
  );

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);

    if (node == null) {
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        String? nullableString(dynamic value) {
          if (value == null || value.toString() == 'null') {
            return null;
          }

          return value.toString();
        }

        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        // if (!isVisible) {
        //   return const SizedBox.shrink();
        // }

        final bool showBack =
            props['back'] == true || props['back'] == 'true';

        final String title = props['title']?.toString() ?? '';

        final Color? backgroundColor = parseColor(
          nullableString(props['color']),
        );

        final Color? foregroundColor = parseColor(
          nullableString(props['textColor']),
        );

        final List<dynamic> actions = props['actions'] is List
            ? props['actions'] as List
            : const [];

        // Build the actual AppBar.
        final appBar = AppBar(
          automaticallyImplyLeading: false,
          title: Text(title),
          backgroundColor: _parseBgColor(
            backgroundColor,
            isVisible,
          ),
          foregroundColor: foregroundColor,
          leading: showBack
              ? IconButton(
            onPressed: () {},
            icon: const Icon(Icons.arrow_back),
          )
              : null,
          actions: [
            for (final action in actions)
              if (action is Map)
                IconButton(
                  onPressed: () {},
                  icon: Icon(
                    parseIcon(action['icon']?.toString() ?? ''),
                  ),
                  tooltip: nullableString(action['tooltip']),
                ),
          ],
        );

        // Build the complete SafeArea content.
        final Widget content = hasSafeArea
            ? Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FakeStatusBar(
              backgroundColor: Colors.black38,
              contentColor: Colors.white,
              height: 44,
            ),
            appBar,
          ],
        )
            : appBar;

        return Listener(
          // Capture pointer events from the entire AppBar,
          // including the fake status bar, title, leading, actions,
          // and empty areas.
          behavior: HitTestBehavior.translucent,

          onPointerDown: (event) {
            // Check whether this was a right mouse button.
            if (event.kind == PointerDeviceKind.mouse &&
                (event.buttons & kSecondaryMouseButton) != 0) {
              showContextMenu(
                context: context,
                position: event.position,
                hash: hash,
                onProp: selectMe,
                onDelete: deleteMe,
                onDuplicate: null,
                onSort: null,
              );

              return;
            }

            // Select the component when the user clicks on it.
            selectMe(hash);
          },

          child: SizedBox(
            width: double.infinity,
            child: content,
          ),
        );
      },
    );
  }

  Color? _parseBgColor(Color? color, bool visible) {
    if (!visible) {
      return Colors.grey.withValues(alpha: .25);
    } else {
      return color;
    }
  }
}


// ---------------------------------------------------------------
// RemoteIcon Widget
// ---------------------------------------------------------------
class RemoteIcon extends StatelessWidget {
  final String hash;

  const RemoteIcon({super.key, required this.hash});

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);
    if (node == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        final double size = (props['size'] as num?)?.toDouble() ?? 24.0;

        final iconWidget = Padding(
          padding: parseEdgeInsets(props['padding']?.toString()),
          child: Icon(
            parseIcon(props['icon'].toString()),
            size: size,
            color: parseColor(props['color']?.toString()),
          ),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            selectMe(hash);
          },
          // Triggered when the user right-clicks.
          onSecondaryTapUp: (details) {
            showContextMenu(
              context: context,

              // The exact mouse position.
              position: details.globalPosition,

              // Pass the component identity.
              hash: hash,

              // Pass the common action handlers.
              onProp: selectMe,
              onDelete: deleteMe,
              onDuplicate: duplicateMe,

              // This will be null for Text/Icon/etc.
              onSort: null,
            );
          },
          child: Opacity(
            opacity: isVisible ? 1.0 : .25,
            child: Container(
              alignment: parseAlignment(props['align'].toString()),
              child: iconWidget,
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------
// RemotePreloader Widget
// ---------------------------------------------------------------
class RemotePreloader extends StatelessWidget {
  final String hash;

  const RemotePreloader({super.key, required this.hash});

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);
    if (node == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => selectMe(hash),
          // Triggered when the user right-clicks.
          onSecondaryTapUp: (details) {
            showContextMenu(
              context: context,

              // The exact mouse position.
              position: details.globalPosition,

              // Pass the component identity.
              hash: hash,

              // Pass the common action handlers.
              onProp: selectMe,
              onDelete: deleteMe,
              onDuplicate: duplicateMe,

              // This will be null for Text/Icon/etc.
              onSort: null,
            );
          },
          child: Opacity(
            opacity: isVisible ? 1.0 : .25,
            child: Container(
              alignment: parseAlignmentVertical(props['align']?.toString()),
              padding: parseEdgeInsets(props['padding']?.toString()),
              child: SizedBox(
                height: (props['height'] as num?)?.toDouble(),
                width: (props['width'] as num?)?.toDouble(),
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(
                    parseColor(props['color']?.toString()) ?? Colors.blue,
                  ),
                  strokeWidth: (props['stroke'] as num?)?.toDouble(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}


// ---------------------------------------------------------------
// RemoteButton Widget
// ---------------------------------------------------------------
class RemoteButton extends StatelessWidget {
  final String hash;

  const RemoteButton({super.key, required this.hash});

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);
    if (node == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        final bool noText =
            props['noText'] == true || props['noText'] == 'true';

        final bool noIcon =
            props['noIcon'] == true || props['noIcon'] == 'true';



        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            selectMe(hash);
          },
          onSecondaryTapUp: (details) {
            showContextMenu(
              context: context,
              position: details.globalPosition,
              hash: hash,
              onProp: selectMe,
              onDelete: deleteMe,
              onDuplicate: duplicateMe,
              onSort: null,
            );
          },
          child: Opacity(
            opacity: isVisible ? 1.0 : .25,
            child: Container(
              margin: parseEdgeInsets(props['margin']?.toString()),
              width: parseDimension(props['width']?.toString(), context),
              height: parseDimension(props['height']?.toString(), context, isWidth: false),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: parseColor(props['color']?.toString()),
                  foregroundColor: parseColor(props['textColor']?.toString()),
                  padding: parseEdgeInsets(props['padding']?.toString()),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      double.tryParse(
                        props['borderRadius']?.toString() ?? '',
                      ) ??
                          0,
                    ),
                  ),
                ),
                onPressed: () {
                  selectMe(hash);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!noIcon)
                      Icon(
                        parseIcon(props['icon'].toString()),
                        size: props['iconSize'],
                        color: parseColor(props['textColor']?.toString()),
                      ),
                    if (!noIcon && !noText)
                      const SizedBox(width: 8),
                    if (!noText)
                      Text(
                        props['text']?.toString() ?? '',
                        style: TextStyle(
                          fontSize:
                          (props['fontSize'] as num?)?.toDouble() ?? 15,
                          color: parseColor(props['textColor']?.toString()),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}




// ---------------------------------------------------------------
// RemoteCircleButton Widget
// ---------------------------------------------------------------
class RemoteCircleButton extends StatelessWidget {
  final String hash;

  const RemoteCircleButton({super.key, required this.hash});

  @override
  Widget build(BuildContext context) {
    final node = nodeStore.get(hash);
    if (node == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: node,
      builder: (context, _) {
        final props = node.props;

        final bool isVisible =
            props['visible'] != false && props['visible'] != 'false';

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            selectMe(hash);
          },
          onSecondaryTapUp: (details) {
            showContextMenu(
              context: context,
              position: details.globalPosition,
              hash: hash,
              onProp: selectMe,
              onDelete: deleteMe,
              onDuplicate: duplicateMe,
              onSort: null,
            );
          },
          child: Opacity(
            opacity: isVisible ? 1.0 : .25,
            child: Container(
              margin: parseEdgeInsets(props['margin']?.toString()),
              child: RawMaterialButton(
                onPressed: () {
                  selectMe(hash);
                },
                fillColor: parseColor(props['color']?.toString()),
                shape: const CircleBorder(),
                padding: parseEdgeInsets(props['padding']?.toString()),
                constraints: const BoxConstraints(),
                elevation: 0,
                child: Icon(
                  parseIcon(props['icon'].toString()),
                  size: props['iconSize'],
                  color: parseColor(props['iconColor']?.toString()),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}