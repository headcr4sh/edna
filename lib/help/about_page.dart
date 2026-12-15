import 'package:edna/help/mission.dart' show EdnaMission;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/version.dart' show ednaVersionDisplay;
import 'package:material_ui/material_ui.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => AboutPageState();
}

class AboutPageState extends State<AboutPage> {
  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('About E.D.N.A.')), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16.0, 32.0, 16.0, 16.0),
        children: [
          Container(
            width: 96.0,
            height: 96.0,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(color: Colors.black87, blurRadius: 2.0),
              ],
              border: EdnaTheme.frame(
                color: EdnaTheme.orange,
                width: EdnaTheme.strongLine,
              ),
              image: const DecorationImage(
                image: AssetImage("assets/icons/ed_logo_clean.png"),
                fit: BoxFit.scaleDown,
              ),
            ),
          ),
          const SizedBox(height: 16.0),
          Text(
            tr('Elite Dangerous Navigation Assistant'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4.0),
          Text(
            tr('Version {version}', {'version': ednaVersionDisplay}),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: const EdnaMission(),
            ),
          ),
          const SizedBox(height: 32),
          // The notice of the owners of the game, as the community's other
          // tools (Inara, ...) show it.
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Text(
                [
                  tr(
                    'Elite © 1984 David Braben & Ian Bell. Frontier © 1993 David Braben, Frontier: First Encounters © 1995 David Braben and Elite: Dangerous © 2012, 2013 Frontier Developments plc. All rights reserved.',
                  ),
                  tr(
                    '\'Elite\', the Elite logo, the Elite: Dangerous logo, \'Frontier\' and the Frontier logo are registered trademarks of Frontier Developments plc. All rights reserved. All other trademarks and copyrights are acknowledged as the property of their respective owners.',
                  ),
                  tr(
                    'E.D.N.A. is a tool of the community, not affiliated with or endorsed by Frontier Developments plc.',
                  ),
                ].join('\n\n'),
                key: const ValueKey('about-copyright'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
