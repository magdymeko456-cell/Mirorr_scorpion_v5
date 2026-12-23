import 'package:flutter/material.dart';

import '../core/speech/system_tts_service.dart';

/// Local system voice profiles only. Cloud voice cloning is intentionally
/// not part of this lightweight bar.
class VoiceProfileBar extends StatefulWidget {
  const VoiceProfileBar({super.key, required this.ttsService});

  final SystemTtsService ttsService;

  @override
  State<VoiceProfileBar> createState() => _VoiceProfileBarState();
}

class _VoiceProfileBarState extends State<VoiceProfileBar> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.ttsService,
      builder: (context, _) {
        final selected = widget.ttsService.selectedProfile;
        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final profile in SystemVoiceProfile.values)
                ChoiceChip(
                  label: Text(profile.label),
                  selected: selected == profile,
                  tooltip: profile.styleDescription,
                  onSelected: (_) => widget.ttsService.selectProfile(profile),
                ),
            ],
          ),
        );
      },
    );
  }
}
