import 'package:flutter/material.dart';

import '../services/sound_service.dart';

/// 배경음(BGM)과 효과음(SFX)의 ON/OFF 및 세부 볼륨(0~100%)을 개별 조정하는 다이얼로그
Future<void> showSoundSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => const _SoundSettingsDialog(),
  );
}

class _SoundSettingsDialog extends StatefulWidget {
  const _SoundSettingsDialog();

  @override
  State<_SoundSettingsDialog> createState() => _SoundSettingsDialogState();
}

class _SoundSettingsDialogState extends State<_SoundSettingsDialog> {
  final SoundService _sound = SoundService();

  @override
  Widget build(BuildContext context) {
    final bgmPercent = (_sound.bgmVolume * 100).round();
    final sfxPercent = (_sound.sfxVolume * 100).round();

    return AlertDialog(
      backgroundColor: const Color(0xFF1A1E2B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Colors.amber, width: 1.8),
      ),
      title: const Row(
        children: [
          Icon(Icons.tune, color: Colors.amberAccent, size: 22),
          SizedBox(width: 8),
          Text(
            '사운드 세부 설정',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 배경음(BGM) 설정 ──
            Row(
              children: [
                const Icon(
                  Icons.music_note,
                  color: Colors.cyanAccent,
                  size: 18,
                ),
                const SizedBox(width: 6),
                const Text(
                  '배경음 (BGM)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                Text(
                  _sound.bgmEnabled ? '$bgmPercent%' : '음소거',
                  style: TextStyle(
                    color: _sound.bgmEnabled
                        ? Colors.cyanAccent
                        : Colors.white38,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 6),
                Switch(
                  key: const Key('bgm_enable_switch'),
                  value: _sound.bgmEnabled,
                  activeThumbColor: Colors.cyanAccent,
                  onChanged: (_) async {
                    await _sound.toggleBgm();
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
            Slider(
              key: const Key('bgm_volume_slider'),
              value: _sound.bgmVolume,
              divisions: 20,
              activeColor: Colors.cyanAccent,
              inactiveColor: Colors.white24,
              onChanged: _sound.bgmEnabled
                  ? (val) {
                      setState(() {
                        _sound.setBgmVolumeLive(val);
                      });
                    }
                  : null,
              onChangeEnd: _sound.bgmEnabled
                  ? (val) async {
                      await _sound.setBgmVolume(val);
                      if (mounted) setState(() {});
                    }
                  : null,
            ),
            const Divider(color: Colors.white12, height: 18),

            // ── 효과음(SFX) 설정 ──
            Row(
              children: [
                const Icon(
                  Icons.volume_up,
                  color: Colors.amberAccent,
                  size: 18,
                ),
                const SizedBox(width: 6),
                const Text(
                  '효과음 (SFX)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                Text(
                  _sound.sfxEnabled ? '$sfxPercent%' : '음소거',
                  style: TextStyle(
                    color: _sound.sfxEnabled
                        ? Colors.amberAccent
                        : Colors.white38,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 6),
                Switch(
                  key: const Key('sfx_enable_switch'),
                  value: _sound.sfxEnabled,
                  activeThumbColor: Colors.amberAccent,
                  onChanged: (_) async {
                    await _sound.toggleSfx();
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
            Slider(
              key: const Key('sfx_volume_slider'),
              value: _sound.sfxVolume,
              divisions: 20,
              activeColor: Colors.amberAccent,
              inactiveColor: Colors.white24,
              onChanged: _sound.sfxEnabled
                  ? (val) {
                      setState(() {
                        _sound.sfxVolume = val;
                      });
                    }
                  : null,
              onChangeEnd: _sound.sfxEnabled
                  ? (val) async {
                      await _sound.setSfxVolume(val);
                      await _sound.playSfx(SfxType.buff);
                      if (mounted) setState(() {});
                    }
                  : null,
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: const Key('sfx_test_button'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.amberAccent,
                  side: BorderSide(
                    color: Colors.amberAccent.withValues(alpha: 0.65),
                  ),
                ),
                onPressed: _sound.sfxEnabled
                    ? () => _sound.playSfx(SfxType.attack)
                    : null,
                icon: const Icon(Icons.play_arrow, size: 16),
                label: const Text(
                  '효과음 미리 듣기',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.amber,
            foregroundColor: Colors.black,
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            '확인',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}
