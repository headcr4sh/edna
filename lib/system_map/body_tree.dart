import 'package:edna/system_map/system_body.dart';

/// A body and its direct satellites.
final class BodyNode {
  BodyNode(
    this.body, {
    String? system,
    this.placeholder = false,
    this.predicted = false,
  }) : orbitKind =
           body.kind == BodyKind.star &&
               system != null &&
               BodyTree._designation(body.name, system) != null
           ? BodyKind.planet
           : body.kind;

  final SystemBody body;

  /// A numbered star such as ABC 1 occupies a planet's slot. The physical
  /// type on [body] still determines its glyph, scans and parent references.
  final BodyKind orbitKind;

  /// Stars and stellar barycentres form a separate column in the diagram.
  static bool isStellar(BodyNode node) =>
      node.orbitKind == BodyKind.star ||
      (node.body.kind == BodyKind.barycentre && node.children.any(isStellar));

  final bool placeholder;

  /// A position inferred from naming gaps, without a body ID or scan.
  final bool predicted;

  String? _inferredName;

  /// The display name, including a name inferred for a referenced parent.
  String get name => _inferredName ?? body.name;

  final List<BodyNode> children = [];
}

typedef _Designation = ({String stem, bool letter, int ordinal, bool planet});
typedef _OrbitSlot = ({BodyNode? parent, BodyNode slot});

/// The bodies of a system, organised by what they orbit.
final class BodyTree {
  BodyTree._(this.roots);

  final List<BodyNode> roots;

  /// Includes barycentres and other parents named by the journal, even while
  /// their own scans are missing. [system] helps resolve names and orbits.
  /// With [predictMissing], gaps become display-only predictions.
  factory BodyTree.orbital(
    final Iterable<SystemBody> bodies, {
    final String? system,
    final bool predictMissing = true,
  }) {
    final nodes = [for (final body in bodies) BodyNode(body, system: system)];
    // The parent type matters if a barycentre and a star both use ID 0.
    final byId = {
      for (final n in nodes)
        if (n.body.id case final id?) (n.body.kind, id): n,
    };
    final parents = <BodyNode, BodyNode>{};
    for (final node in nodes.toList()) {
      var child = node;
      final seen = {node};
      for (final reference in node.body.parents) {
        final kind = reference.kind;
        if (kind == null) break;
        final parent = byId.putIfAbsent((kind, reference.id), () {
          final placeholder = BodyNode(
            SystemBody(id: reference.id, name: '', kind: kind),
            placeholder: true,
          );
          nodes.add(placeholder);
          return placeholder;
        });
        if (!seen.add(parent)) break;
        // A body's own nearest parent takes precedence over links inferred
        // from the tail of another body's parent chain.
        if (child == node) {
          parents[child] = parent;
        } else {
          parents.putIfAbsent(child, () => parent);
        }
        child = parent;
      }
    }

    if (system != null) {
      final byName = {for (final node in nodes) node.name: node};
      // Older records may omit Parents even when they name a direct satellite.
      for (final node in nodes) {
        if (node.orbitKind != BodyKind.planet || node.body.parents.isNotEmpty) {
          continue;
        }
        final designation = _designation(node.name, system);
        final parent = byName[designation?.stem];
        if (designation != null &&
            parent?.orbitKind ==
                (designation.planet ? BodyKind.star : BodyKind.planet)) {
          parents[node] = parent!;
        }
      }
    }

    final roots = <BodyNode>[];
    final linked = <BodyNode, BodyNode>{};
    for (final node in nodes) {
      final parent = parents[node];
      if (parent == null || _loops(node, parents)) {
        roots.add(node);
      } else {
        parent.children.add(node);
        linked[node] = parent;
      }
    }
    if (system != null) _namePlaceholders(nodes, linked, system);
    for (final node in nodes) {
      _sortOrbits(node.children);
    }
    _sortOrbits(roots);
    if (system != null && predictMissing) {
      _predictGaps(roots, nodes, linked, system);
    }
    return BodyTree._(roots);
  }

  // Generated names start with the exact system name, then an optional star
  // designator, a planet number and successive satellite designators.
  static final _generatedName = RegExp(
    r'^(?:[A-Z]+ )?[1-9][0-9]{0,2}(?: (?:[a-z]|[1-9][0-9]{0,2}))*$',
  );
  static final _planetName = RegExp(r'^(?:[A-Z]+ )?[1-9][0-9]{0,2}$');
  static final _firstLetter = 'a'.codeUnitAt(0);

  static _Designation? _designation(final String name, final String system) {
    if (!name.startsWith('$system ')) return null;
    final relative = name.substring(system.length + 1);
    if (!_generatedName.hasMatch(relative)) return null;
    final split = name.lastIndexOf(' ');
    final suffix = name.substring(split + 1);
    final number = int.tryParse(suffix);
    return (
      stem: name.substring(0, split),
      letter: number == null,
      ordinal: number ?? suffix.codeUnitAt(0) - _firstLetter + 1,
      planet: _planetName.hasMatch(relative),
    );
  }

  static void _namePlaceholders(
    final List<BodyNode> nodes,
    final Map<BodyNode, BodyNode> parents,
    final String system,
  ) {
    final suggestions = <BodyNode, Set<String>>{};
    for (final node in nodes.where((n) => n.orbitKind == BodyKind.planet)) {
      var name = node.name;
      for (
        var parent = parents[node];
        parent != null;
        parent = parents[parent]
      ) {
        if (parent.body.kind == BodyKind.barycentre) continue;
        if (parent.orbitKind != BodyKind.planet) break;
        final designation = _designation(name, system);
        if (designation == null || designation.planet) break;
        name = designation.stem;
        if (parent.placeholder) {
          suggestions.putIfAbsent(parent, () => {}).add(name);
        } else if (parent.name != name) {
          break;
        }
      }
    }
    final occupied = {for (final node in nodes) node.name};
    final counts = <String, int>{};
    for (final names in suggestions.values) {
      for (final name in names) {
        counts.update(name, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    for (final MapEntry(key: node, value: names) in suggestions.entries) {
      if (names.length == 1 &&
          counts[names.single] == 1 &&
          !occupied.contains(names.single)) {
        node._inferredName = names.single;
      }
    }
  }

  // A binary group occupies one slot in its parent's row. Its ordinary
  // missing neighbours belong beside the group, not inside its bracket.
  static _OrbitSlot _orbitSlot(
    final BodyNode node,
    final String stem,
    final Map<BodyNode, BodyNode> parents,
  ) {
    var slot = node;
    var parent = parents[slot];
    while (parent != null && parent.body.kind == BodyKind.barycentre) {
      if (parent.children.any((member) => _matchesBinaryMember(member, stem))) {
        break;
      }
      slot = parent;
      parent = parents[slot];
    }
    return (parent: parent, slot: slot);
  }

  static bool _matchesBinaryMember(final BodyNode member, final String stem) =>
      member.orbitKind == BodyKind.star ||
      member.name == stem ||
      (member.body.kind == BodyKind.barycentre &&
          member.children.any((child) => _matchesBinaryMember(child, stem)));

  static void _predictGaps(
    final List<BodyNode> roots,
    final List<BodyNode> nodes,
    final Map<BodyNode, BodyNode> parents,
    final String system,
  ) {
    final occupied = {for (final node in nodes) node.name};
    final families =
        <(BodyNode?, String, bool), List<({BodyNode slot, int ordinal})>>{};
    for (final node in nodes.where((n) => n.orbitKind == BodyKind.planet)) {
      final designation = _designation(node.name, system);
      if (designation == null) continue;
      final (parent: parent, slot: slot) = _orbitSlot(
        node,
        designation.stem,
        parents,
      );
      if (parent == null && !designation.planet) continue;
      final key = (parent, designation.stem, designation.letter);
      families.putIfAbsent(key, () => []).add((
        slot: slot,
        ordinal: designation.ordinal,
      ));
    }
    for (final MapEntry(key: (parent, stem, letter), value: observed)
        in families.entries) {
      final siblings = parent?.children ?? roots;
      observed.sort((a, b) => a.ordinal.compareTo(b.ordinal));
      var next = 1;
      for (final (slot: slot, ordinal: ordinal) in observed) {
        final unknown = <BodyNode>[];
        for (; next < ordinal; next++) {
          final suffix = letter
              ? String.fromCharCode(_firstLetter + next - 1)
              : '$next';
          final name = '$stem $suffix';
          if (occupied.add(name)) {
            unknown.add(
              BodyNode(
                SystemBody(id: null, name: name, kind: BodyKind.planet),
                predicted: true,
              ),
            );
          }
        }
        if (unknown.isNotEmpty) {
          siblings.insertAll(siblings.indexOf(slot), unknown);
        }
        if (next == ordinal) next++;
      }
    }
  }

  static bool _loops(
    final BodyNode node,
    final Map<BodyNode, BodyNode> parents,
  ) {
    final seen = <BodyNode>{};
    for (
      BodyNode? current = node;
      current != null;
      current = parents[current]
    ) {
      if (!seen.add(current)) return true;
    }
    return false;
  }

  static void _sortOrbits(final List<BodyNode> nodes) {
    if (nodes.length < 2) return;
    // A binary's stars share a parent with its planets, but their axes
    // describe the binary itself. Sort each group independently.
    final stars = nodes.where(BodyNode.isStellar).toList();
    if (stars.isEmpty || stars.length == nodes.length) {
      _sortGroup(nodes, stellar: stars.isNotEmpty);
      return;
    }
    final planets = nodes.where((n) => !BodyNode.isStellar(n)).toList();
    _sortGroup(stars, stellar: true);
    _sortGroup(planets, stellar: false);
    nodes
      ..clear()
      ..addAll(stars)
      ..addAll(planets);
  }

  static void _sortGroup(List<BodyNode> nodes, {required bool stellar}) {
    final byDistance =
        !stellar && nodes.every((n) => n.body.semiMajorAxisAu != null);
    final byId = nodes.any(
      (final n) => n.name.isEmpty || n.body.kind == BodyKind.barycentre,
    );
    nodes.sort((final a, final b) {
      if (byDistance) {
        final order = a.body.semiMajorAxisAu!.compareTo(
          b.body.semiMajorAxisAu!,
        );
        if (order != 0) return order;
      }
      if (!byId) {
        final order = compareNames(a.name, b.name);
        if (order != 0) return order;
      }
      return (a.body.id ?? 0).compareTo(b.body.id ?? 0);
    });
  }

  static final _number = RegExp(r'\d+');

  /// Compare body designations numerically at every level, including moons.
  static int compareNames(String a, String b) =>
      _nameOrder(a).compareTo(_nameOrder(b));

  static String _nameOrder(final String name) => name
      .toLowerCase()
      .replaceAllMapped(_number, (final m) => m[0]!.padLeft(16, '0'));
}
