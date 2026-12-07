import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/combat_engine.dart';
import '../models/art_assets.dart';
import '../models/boss_model.dart';
import '../models/card_model.dart';
import '../services/game_save_service.dart';
import '../services/sound_service.dart';
import '../widgets/attribute_affinity_chart.dart';
import '../widgets/combat_vfx_overlay.dart';
import '../widgets/oltrite_boss_stage.dart';
import '../widgets/sound_settings_dialog.dart';
import '../widgets/tutorial_dialog.dart';
import 'result_screen.dart';

class BattleScreen extends StatefulWidget {
  final Map<JobClass, List<CardModel>> equippedDecks;
  final JobClass initialPlayerJob;
  final BossId bossId;
  final bool isTutorialMode;
  final BossModel? customBoss;

  const BattleScreen({
    super.key,
    required this.equippedDecks,
    this.initialPlayerJob = JobClass.mercenary,
    this.bossId = BossId.oltrite,
    this.isTutorialMode = false,
    this.customBoss,
  });

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen>
    with TickerProviderStateMixin {
  late CombatEngine _engine;
  late final AnimationController _vfxController;
  late final AnimationController _shakeController;

  // 레이드 메인 플레이 직업 및 현재 조작 중인 캐릭터
  late JobClass _mainPlayerJob;
  late JobClass _currentControlJob;

  // 현재 지정된 공격 타겟 부위 & 마우스 호버 부위
  BossPartType _currentTargetPart = BossPartType.body;
  BossPartType? _selectedEnemyTarget;
  JobClass? _selectedAllyTarget;
  CardModel? _pendingTargetCard;
  BossPartType? _hoveredBossPart;

  bool get _isWaitingForAllyTarget =>
      _pendingTargetCard != null && _pendingTargetCard!.isAllyTargetCard;

  bool get _isWaitingForAllAllyTarget =>
      _pendingTargetCard != null && _pendingTargetCard!.isAllAllyTargetCard;

  bool get _isWaitingForEnemyTarget =>
      _pendingTargetCard != null && _pendingTargetCard!.isEnemyTargetCard;

  bool get _isWaitingForAllEnemyTarget =>
      _pendingTargetCard != null && _pendingTargetCard!.isAllEnemyTargetCard;

  // 전투 연출 배속 (현재 고속 연출을 x2.0 기준으로 하여 x1, x1.5, x2 선택 가능)
  static const List<double> _battleSpeedOptions = [1.0, 1.5, 2.0];
  double _battleSpeed = 1.5;

  int _scaledMs(int baseAt2xMs) =>
      math.max(20, (baseAt2xMs * (2.0 / _battleSpeed)).round());

  String get _battleSpeedLabel =>
      _battleSpeed == 1.5 ? 'x1.5' : 'x${_battleSpeed.round()}';

  void _cycleBattleSpeed() {
    unawaited(SoundService().playSfx(SfxType.click));
    setState(() {
      final idx = _battleSpeedOptions.indexOf(_battleSpeed);
      _battleSpeed =
          _battleSpeedOptions[(idx + 1) % _battleSpeedOptions.length];
    });
  }

  // AI 자동 / Manual 수동 토글 모드
  bool _isAutoAi = true;

  // 튜토리얼 1~4턴(4직업 각 1턴씩) 동안 AI 모드 강제 활성화 (5턴부터 자유 전환 가능)
  bool get _isTutorialAiLocked =>
      widget.isTutorialMode && _engine.turnNumber <= 4;

  // 튜토리얼 5턴 진입 후 자유 전투 안내 배너 닫힘 여부
  bool _tutorialFreePlayNoticeDismissed = false;

  // 튜토리얼 1~4턴 시작 시 화면 중앙 적 정보 + 지정 카드 안내 오버레이 표시 여부
  bool _showTutorialCenterOverlay = false;

  // 원작 우아사하 내비게이터 대화 스텝 인덱스 (0: 스토리/상황 설명 -> 1: 적 정보 & 지정 카드 미션)
  int _tutorialDialogueStep = 0;

  /// 현재 튜토리얼 턴의 핵심 지정 미션 직업 (1턴 용병 -> 2턴 부호 -> 3턴 도적 -> 4턴 가희)
  JobClass get _tutorialFocusJob {
    switch (_engine.turnNumber) {
      case 1:
        return JobClass.mercenary;
      case 2:
        return JobClass.wealthy;
      case 3:
        return JobClass.thief;
      case 4:
        return JobClass.bard;
      default:
        return JobClass.mercenary;
    }
  }

  /// 현재 튜토리얼 턴(1~4턴)에 반드시 선택해야 하는 지정 카드 반환
  CardModel? _tutorialRequiredCardForTurn() {
    if (!widget.isTutorialMode || _engine.turnNumber > 4) return null;
    final focusJob = _tutorialFocusJob;
    final member = _engine.party[focusJob];
    if (member == null || member.isDead || member.hand.isEmpty) return null;

    // 이미 선택된 카드 중 현재 손패에 있는 것이 있다면 우선 유지
    final selected = member.selectedActions.map((a) => a.card).toList();
    final affordable = member.hand
        .where(
          (c) =>
              c.cost <= member.currentAp ||
              selected.any((s) => s.id == c.id),
        )
        .toList();
    if (affordable.isEmpty) return null;

    if (_engine.turnNumber == 1) {
      // 1턴(용병): 드래곤(풍) 약점 불속성 공격 카드 우선
      final fireAtk = affordable
          .where((c) => c.isAttackCard && c.attribute == CardAttribute.fire)
          .toList();
      if (fireAtk.isNotEmpty) return fireAtk.first;
      final anyAtk = affordable.where((c) => c.isAttackCard).toList();
      if (anyAtk.isNotEmpty) return anyAtk.first;
    } else if (_engine.turnNumber == 2) {
      // 2턴(부호): 방어 카드 우선
      final defs = affordable.where((c) => c.isDefenseCard).toList();
      if (defs.isNotEmpty) return defs.first;
    } else if (_engine.turnNumber == 3) {
      // 3턴(도적): 디버프/마법공격 카드 우선
      final debuffs = affordable.where((c) => c.isDebuffCard).toList();
      if (debuffs.isNotEmpty) return debuffs.first;
    } else if (_engine.turnNumber == 4) {
      // 4턴(가희): 전체 힐 카드 우선
      final heals = affordable.where((c) => c.isHealCard).toList();
      if (heals.isNotEmpty) return heals.first;
    }
    return affordable.first;
  }

  /// 현재 튜토리얼 턴의 지정 카드가 선택 완료되었는지 여부
  bool get _isTutorialRequiredCardSelected {
    if (!widget.isTutorialMode || _engine.turnNumber > 4) return true;
    final req = _tutorialRequiredCardForTurn();
    if (req == null) return true;
    final member = _engine.party[_tutorialFocusJob];
    if (member == null) return true;
    return member.selectedActions.any((a) => a.card.id == req.id);
  }

  // 전투 동안 달성한 최고 속성 체인 기록
  int _maxChain = 1;

  // 최근 전투 로그 한 줄
  String _lastLogMessage = '전투 개시! 화속성으로 콩나무 [무기]를 우선 파괴하세요.';

  // 순차 턴 연출 상태
  bool _isResolvingPlayback = false;
  CardActionResult? _playbackAction;
  String? _bossAttackBanner;
  CombatVfxKind? _activeVfxKind;
  CombatMotionType _activeMotionType = CombatMotionType.standardVfx;
  CardAttribute _activeVfxAttr = CardAttribute.fire;
  Offset _activeVfxOrigin = const Offset(720, 290);
  Offset _activeCastOrigin = const Offset(260, 434);
  BossPartType? _vfxTargetPart;
  FloatingCombatNumber? _floatingNumber;
  final Map<BossPartType, double> _displayBossHpRatios = {};
  final Map<BossPartType, double> _trailBossHpRatios = {};
  bool _isHitStopActive = false;

  // 원작 스타일 턴 페이즈 전환 중앙 알림 배너 상태
  String? _phaseBannerTitle;
  String? _phaseBannerSubtitle;
  Color _phaseBannerColor = Colors.cyanAccent;
  Timer? _initialTurnBannerTimer;

  // 첫 전투 초보자 조작 가이드 배너 상태
  bool _showBattleGuideBanner = false;
  int _battleGuideStep = 0;

  static const List<String> _battleGuideMessages = [
    '① 하단 손패 카드를 클릭해 선택하세요. (우클릭 또는 [i] 버튼으로 상세 효과 확인)',
    '② 공격/디버프 카드는 상단 보스 체력바를, 힐/방어 카드는 좌측 아군(또는 ALL)을 클릭하세요.',
    '③ 카드 선택을 마치면 우측 하단 [전투개시] 버튼을 눌러 공격을 시작하세요!',
  ];

  @override
  void initState() {
    super.initState();
    _mainPlayerJob = widget.initialPlayerJob;
    _currentControlJob = widget.initialPlayerJob;
    if (widget.isTutorialMode) {
      _isAutoAi = true;
      _showTutorialCenterOverlay = true;
    }
    _engine = CombatEngine(
      decks: widget.equippedDecks,
      boss: widget.customBoss ??
          (widget.isTutorialMode
              ? BossModel.createTutorialOltrite()
              : BossModel.createById(widget.bossId)),
      random: widget.isTutorialMode ? math.Random(42) : null,
    );
    if (widget.isTutorialMode) {
      _currentControlJob = _tutorialFocusJob;
    }
    _lastLogMessage = _engine.boss.strategyHint;
    _vfxController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    // AI 자동 모드 기본 활성화 시 동료 3명 자동 선택
    if (_isAutoAi) {
      _engine.autoSelectAllAI(playerJob: _currentControlJob);
    }

    SoundService().startBattleBgm();

    // 최초 전투 진입 시 핵심 조작 가이드 배너 자동 표시 (튜토리얼 전용 모드에서는 전용 배너 사용)
    final saveService = GameSaveService();
    _showBattleGuideBanner =
        !widget.isTutorialMode && saveService.isLoaded && !saveService.battleTipSeen;

    // 1턴 시작 중앙 페이즈 알림 표시 (0.9초 후 자동 소멸)
    _phaseBannerTitle = 'PLAYER TURN START';
    _phaseBannerSubtitle = '제 1 턴 · 아군 턴 시작';
    _phaseBannerColor = Colors.cyanAccent;
    _initialTurnBannerTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _phaseBannerTitle = null;
          _phaseBannerSubtitle = null;
        });
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndShowEnrageNotification();
    });
  }

  @override
  void dispose() {
    _initialTurnBannerTimer?.cancel();
    SoundService().stopBgm();
    _vfxController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Color _getAttributeColor(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return Colors.red.shade700;
      case CardAttribute.wind:
        return Colors.green.shade700;
      case CardAttribute.water:
        return Colors.blue.shade700;
      case CardAttribute.light:
        return Colors.amber.shade700;
      case CardAttribute.dark:
        return Colors.deepPurple.shade600;
    }
  }

  /// 속성 아이콘/이모지 헬퍼
  String _getAttributeIcon(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return '🔥';
      case CardAttribute.wind:
        return '🌪';
      case CardAttribute.water:
        return '💧';
      case CardAttribute.light:
        return '✨';
      case CardAttribute.dark:
        return '🌙';
    }
  }

  /// 보스 부위별 약점 속성 반환
  CardAttribute _getWeaknessAttribute(CardAttribute attr) {
    switch (attr) {
      case CardAttribute.fire:
        return CardAttribute.water; // 불의 약점은 물
      case CardAttribute.water:
        return CardAttribute.wind; // 물의 약점은 바람
      case CardAttribute.wind:
        return CardAttribute.fire; // 바람의 약점은 불
      case CardAttribute.light:
        return CardAttribute.dark; // 빛의 약점은 어둠
      case CardAttribute.dark:
        return CardAttribute.light; // 어둠의 약점은 빛
    }
  }

  // 타겟 부위 변경 (카드 선선택 -> 보스 후선택 / 보스 먼저 클릭 시 정보 확인 및 포커스)
  void _selectTargetPart(BossPartType partType) {
    final part = _engine.boss.getPart(partType);
    if (part.isDestroyed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${part.name}은(는) 이미 파괴되었습니다! 다른 부위를 노리세요.'),
          duration: const Duration(seconds: 1),
          backgroundColor: Colors.redAccent.shade700,
        ),
      );
      return;
    }

    final pending = _pendingTargetCard;
    setState(() {
      _currentTargetPart = partType;
      if (pending != null && pending.isEnemyTargetCard) {
        _selectedEnemyTarget = partType;
        _pendingTargetCard = null;
        _commitCardSelection(pending, targetPart: partType);
      } else {
        // 보스 정보를 확인하기 위해 보스를 먼저 클릭한 경우에도 정상 선택/정보 표시
        _selectedEnemyTarget = partType;
        SoundService().playSfx(SfxType.click);
        final weakAttr = _getWeaknessAttribute(part.attribute);
        _lastLogMessage =
            '보스 정보: [${part.name}] ${part.attribute.label}속성 (약점: ${weakAttr.label}) · '
            'HP ${part.currentHp}/${part.maxHp} — 카드를 선택한 뒤 보스를 클릭해 공격하세요!';
      }
    });
  }

  // 아군 전체(ALL) 타겟 확정 (좌측 ALL 버튼 클릭 시)
  void _commitAllAllyTarget() {
    final pending = _pendingTargetCard;
    if (pending == null || !pending.isAllAllyTargetCard) return;
    setState(() {
      _selectedAllyTarget = null;
      _pendingTargetCard = null;
      _commitCardSelection(pending);
    });
  }

  // 적 전체(ALL) 타겟 확정 (중앙 황금 ALL 레티클 클릭 시)
  void _commitAllEnemyTarget() {
    final pending = _pendingTargetCard;
    if (pending == null || !pending.isAllEnemyTargetCard) return;
    setState(() {
      _selectedEnemyTarget = _currentTargetPart;
      _pendingTargetCard = null;
      _commitCardSelection(pending, targetPart: _currentTargetPart);
    });
  }

  // 버프·힐 카드용 아군 대상 선택
  void _selectAllyTarget(JobClass allyJob) {
    final ally = _engine.party[allyJob];
    if (ally == null || ally.isDead) return;

    final pending = _pendingTargetCard;
    setState(() {
      _selectedAllyTarget = allyJob;
      if (pending != null && pending.isAllyTargetCard) {
        _pendingTargetCard = null;
        if (pending.isAllAllyTargetCard) {
          _commitCardSelection(pending);
        } else {
          _commitCardSelection(pending, targetAlly: allyJob);
        }
      } else {
        SoundService().playSfx(SfxType.click);
        _lastLogMessage = '버프/힐 대상 아군 지정: [${allyJob.label}]';
      }
    });
  }

  // 카드 선택 확정 및 카드 유형별 전용 효과음 재생
  void _commitCardSelection(
    CardModel card, {
    BossPartType? targetPart,
    JobClass? targetAlly,
  }) {
    final resolvedPart = targetPart ?? _currentTargetPart;
    final success = _engine.selectCard(
      _currentControlJob,
      card,
      targetPart: resolvedPart,
      targetAlly: targetAlly,
    );

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'AP가 부족합니다! (필요: ${card.cost} / 잔여: ${_engine.party[_currentControlJob]!.currentAp})',
          ),
          duration: const Duration(seconds: 1),
          backgroundColor: Colors.orangeAccent.shade700,
        ),
      );
      return;
    }

    SoundService().playSfx(SoundService.sfxTypeForCard(card));
    final part = _engine.boss.getPart(resolvedPart);
    final chain = _engine.currentChainCounts[card.attribute] ?? 1;
    final chainMult = CombatEngine.getChainMultiplier(chain);
    final attrMult = CombatEngine.getAttributeMultiplier(
      card.attribute,
      part.attribute,
    );

    String effectSummary = '';
    if (card.isDefenseCard) {
      final val = (card.value * chainMult).round();
      effectSummary = '파티 방어막 +$val ($chain체인)';
    } else if (card.isHealCard) {
      final val = (card.value * chainMult).round();
      effectSummary = '아군 전체 힐 +$val ($chain체인)';
    } else if (card.isDebuffCard) {
      final val = (card.value * chainMult * attrMult).round();
      effectSummary = '마법피해 $val & 공격력 디버프 ($chain체인, ${attrMult}x)';
    } else {
      final val = (card.value * chainMult * attrMult).round();
      effectSummary = '물리피해 $val ($chain체인, ${attrMult}x)';
    }

    if (card.drawBonus > 0) {
      effectSummary += ' | 드로우 +${card.drawBonus}장';
    }

    final String targetLabel;
    if (card.isAllAllyTargetCard) {
      targetLabel = '아군 전체(ALL)';
    } else if (targetAlly != null) {
      targetLabel = '${targetAlly.label}(아군)';
    } else if (card.isAllEnemyTargetCard) {
      targetLabel = '적 전체(ALL)';
    } else {
      targetLabel = part.name;
    }
    _lastLogMessage = '[${card.name}] $effectSummary -> $targetLabel';
  }

  // 카드 터치 (선택/해제 토글 + 아군/적 타겟 필수 확인)
  void _onCardTap(CardModel card) {
    final member = _engine.party[_currentControlJob]!;
    final isAlreadySelected = member.selectedActions.any((a) => a.card.id == card.id);

    setState(() {
      if (isAlreadySelected) {
        SoundService().playSfx(SfxType.click);
        _engine.deselectCard(_currentControlJob, card);
        if (_pendingTargetCard?.id == card.id) {
          _pendingTargetCard = null;
        }
        _lastLogMessage = '[${card.name}] 카드 선택이 해제되었습니다.';
        return;
      }

      if (_pendingTargetCard?.id == card.id) {
        SoundService().playSfx(SfxType.click);
        _pendingTargetCard = null;
        _lastLogMessage = '[${card.name}] 대상 선택이 취소되었습니다.';
        return;
      }

      if (!_engine.canSelectCard(_currentControlJob, card)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'AP가 부족합니다! (필요: ${card.cost} / 잔여: ${member.currentAp})',
            ),
            duration: const Duration(seconds: 1),
            backgroundColor: Colors.orangeAccent.shade700,
          ),
        );
        return;
      }

      // 1) 버프/방어/힐 카드: 전체 범위면 좌측 ALL 표시, 단일 범위면 특정 아군 지정 요청
      if (card.isAllyTargetCard) {
        _pendingTargetCard = card;
        SoundService().playSfx(SfxType.click);
        _lastLogMessage = card.isAllAllyTargetCard
            ? '[${card.name}] 선택됨! 좌측 [ALL] 영역을 클릭해 아군 전체에 적용하세요!'
            : '[${card.name}] 선택됨! 사용 대상 아군을 좌측에서 클릭해 선택하세요!';
        return;
      }

      // 2) 공격/디버프 카드: 전체 범위면 중앙 ALL 표시, 단일 범위면 보스 체력바 클릭
      _pendingTargetCard = card;
      SoundService().playSfx(SfxType.click);
      _lastLogMessage = card.isAllEnemyTargetCard
          ? '[${card.name}] 선택됨! 중앙 [ALL] 마크를 클릭해 적 전체를 공격하세요!'
          : '[${card.name}] 선택됨! 공격할 적(보스) 체력바를 클릭해 선택하세요!';
    });
  }

  // 카드의 세부 효과 모달 다이얼로그
  void _showCardDetailModal(CardModel card) {
    final member = _engine.party[_currentControlJob]!;
    final isSelected = member.selectedActions.any((a) => a.card.id == card.id);
    final targetPart = _engine.boss.getPart(_currentTargetPart);
    final chain = _engine.currentChainCounts[card.attribute] ?? 1;
    final chainMult = CombatEngine.getChainMultiplier(chain);
    final attrMult = CombatEngine.getAttributeMultiplier(
      card.attribute,
      targetPart.attribute,
    );

    // 역할별 세부 효과 설명
    String roleDetailText = '';
    String calculatedEffectText = '';

    if (card.isDefenseCard) {
      final defVal = (card.value * chainMult).round();
      roleDetailText =
          '🛡 [부호 방어 지원]\n체인 배율이 적용된 방어막을 파티 전체에 전개하여, 이번 턴 보스의 강력한 공격 피해를 일괄 경감/흡수합니다.';
      calculatedEffectText =
          '기본 수치 ${card.value} × 체인배율 ${chainMult.toStringAsFixed(1)}x = 파티 방어막 +$defVal DEF';
    } else if (card.isHealCard) {
      final healVal = (card.value * chainMult).round();
      roleDetailText =
          '💖 [가희 전체 치유]\n신성한 치유의 기도로 생존한 파티원 전원의 체력(HP)을 일괄 회복합니다. 체인이 높을수록 힐량이 비례 증가합니다.';
      calculatedEffectText =
          '기본 수치 ${card.value} × 체인배율 ${chainMult.toStringAsFixed(1)}x = 아군 전원 회복 +$healVal HP';
    } else if (card.isDebuffCard) {
      final dmgVal = (card.value * chainMult * attrMult).round();
      final debuffVal = (card.value * 0.20 * chainMult).round();
      roleDetailText =
          '🔮 [도적 마법공격 및 디버프]\n대상 부위에 마법 피해를 입히고, 수치의 20%만큼 보스의 공격력을 즉시 약화시켜 파티의 생존을 지원합니다.';
      calculatedEffectText =
          '기본 ${card.value} × 체인 ${chainMult.toStringAsFixed(1)}x × 상성 ${attrMult.toStringAsFixed(1)}x = 마법피해 $dmgVal DMG\n(보스 공격력 -$debuffVal 약화)';
    } else {
      final dmgVal = (card.value * chainMult * attrMult).round();
      roleDetailText =
          '⚔ [용병 물리 강타]\n대상 부위에 강력한 물리 일격을 가합니다. 약점 속성을 찌르면 2.0배의 폭발적인 상성 데미지를 줍니다.';
      calculatedEffectText =
          '기본 ${card.value} × 체인 ${chainMult.toStringAsFixed(1)}x × 상성 ${attrMult.toStringAsFixed(1)}x = 물리피해 $dmgVal DMG';
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _getAttributeColor(card.attribute),
              width: 2,
            ),
          ),
          title: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 44,
                  height: 58,
                  child: ArtAssets.buildCardArtImage(card),
                ),
              ),
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 12,
                backgroundColor: _getAttributeColor(card.attribute),
                child: Text(
                  '${card.cost}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '${card.rarity.isNotEmpty ? "[${card.rarity}] " : ""}${card.attribute.label} 속성 | ${card.job.label} (${card.job.role})',
                      style: TextStyle(
                        color: Colors.amber.shade200,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (card.drawBonus > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.cyan.shade900,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.cyanAccent),
                  ),
                  child: Text(
                    '드로우 +${card.drawBonus}',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 역할 및 효과 설명 박스
                  if (card.effect.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade900.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade700),
                      ),
                      child: Text(
                        '📜 카드 효과: ${card.effect}',
                        style: TextStyle(
                          color: Colors.amber.shade100,
                          fontSize: 11,
                        ),
                      ),
                    ),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F27),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      roleDetailText,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // 특수 드로우 보너스 안내 (있는 경우)
                  if (card.drawBonus > 0)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.cyan.shade900.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.cyanAccent),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.add_card, color: Colors.cyanAccent, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '★ 드로우 지원: 이 카드를 내면 다음 턴 시작 시 파티원 전원의 드로우가 +${card.drawBonus}장 증가합니다! (최대 5장 한도)',
                              style: const TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 실시간 시너지 계산 박스
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black38,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '현재 타겟: ${targetPart.name}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _getAttributeColor(targetPart.attribute),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${targetPart.attribute.label} 속성',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white12, height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '속성 상성: ${attrMult == 2.0 ? '상극 우세 (2.0x)' : (attrMult == 0.5 ? '역상성 열세 (0.5x)' : '보통 (1.0x)')}',
                              style: TextStyle(
                                color: attrMult == 2.0
                                    ? Colors.amber
                                    : (attrMult == 0.5
                                        ? Colors.redAccent
                                        : Colors.white70),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '동일 속성 체인: $chain체인 (${chainMult}x)',
                              style: TextStyle(
                                color: chain >= 2
                                    ? Colors.greenAccent
                                    : Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            calculatedEffectText,
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isSelected
                    ? Colors.grey.shade700
                    : Colors.amber.shade700,
                foregroundColor: isSelected ? Colors.white : Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _onCardTap(card);
              },
              icon: Icon(
                isSelected ? Icons.remove_circle_outline : Icons.check_circle_outline,
                size: 16,
              ),
              label: Text(
                isSelected ? '선택 취소' : '이 카드 선택',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  // 레이드 도중 후퇴(나가기) 확인 다이얼로그
  void _confirmRetreat() {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Colors.redAccent.withValues(alpha: 0.7),
              width: 1.5,
            ),
          ),
          title: const Row(
            children: [
              Icon(Icons.exit_to_app, color: Colors.redAccent),
              SizedBox(width: 8),
              Text(
                '레이드 후퇴',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            ],
          ),
          content: const Text(
            '현재 진행 중인 레이드를 포기하고 나가시겠습니까?\n진행 중인 전투 기록은 저장되지 않습니다.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                '계속 전투',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            if (Navigator.of(context).canPop())
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo.shade700,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).pop();
                },
                child: const Text('덱 편성으로'),
              ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              child: const Text('로비로 나가기'),
            ),
          ],
        );
      },
    );
  }

  // AI 자동 모드 토글
  void _toggleAiMode(bool value) {
    setState(() {
      _isAutoAi = value;
      if (_isAutoAi) {
        // AI 모드로 전환 시 메인 플레이어 직업을 유지하고 나머지 동료 3인 AI 자동 선택
        _currentControlJob = _mainPlayerJob;
        _engine.autoSelectAllAI(playerJob: _currentControlJob);
      }
    });
  }

  /// 화면 중앙 턴 페이즈 전환 알림 배너를 잠깐 표시합니다.
  Future<void> _flashPhaseBanner(
    String title,
    String subtitle,
    Color color, {
    int durationMs = 240,
  }) async {
    if (!mounted) return;
    _vfxController.duration = Duration(milliseconds: _scaledMs(durationMs));
    setState(() {
      _phaseBannerTitle = title;
      _phaseBannerSubtitle = subtitle;
      _phaseBannerColor = color;
    });
    await _vfxController.forward(from: 0);
    if (!mounted) return;
    setState(() {
      _phaseBannerTitle = null;
      _phaseBannerSubtitle = null;
    });
  }

  // 턴 종료 및 순차 연출 후 정산 결과 표시
  Future<void> _resolveTurn() async {
    if (_isResolvingPlayback) return;

    // 튜토리얼 1~3턴: 지정된 카드를 선택해야만 다음 턴으로 진행 가능
    if (widget.isTutorialMode && !_isTutorialRequiredCardSelected) {
      final focusJob = _tutorialFocusJob;
      final reqCard = _tutorialRequiredCardForTurn();
      setState(() {
        _currentControlJob = focusJob;
        _showTutorialCenterOverlay = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              reqCard != null
                  ? '튜토리얼 미션: [${focusJob.label}]의 지정 카드 [${reqCard.name}]을(를) 먼저 선택하고 대상을 클릭하세요!'
                  : '튜토리얼 미션 카드를 먼저 선택해 주세요!',
            ),
            backgroundColor: Colors.amber.shade900,
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }

    _initialTurnBannerTimer?.cancel();

    if (_isAutoAi) {
      _engine.autoSelectAllAI(playerJob: _currentControlJob);
    }

    // 0. 아군 턴 종료 중앙 배너
    await _flashPhaseBanner(
      'PLAYER TURN END',
      '제 ${_engine.turnNumber} 턴 · 아군 턴 종료',
      Colors.amberAccent,
      durationMs: 260,
    );
    if (!mounted) return;

    // 턴 정산 전 보스 부위별 HP 스냅샷 (순차 타격마다 실시간 차감 · 잔상 게이지 연출용)
    final preHps = <BossPartType, int>{
      for (final p in BossPartType.values) p: _engine.boss.getPart(p).currentHp,
    };
    final preRatios = <BossPartType, double>{
      for (final p in BossPartType.values) p: _engine.boss.getPart(p).hpRatio,
    };

    final report = _engine.resolveTurn();

    final postHps = <BossPartType, int>{
      for (final p in BossPartType.values) p: _engine.boss.getPart(p).currentHp,
    };
    final simulatedHps = Map<BossPartType, int>.from(preHps);
    final totalActionDamageByPart = <BossPartType, int>{
      for (final p in BossPartType.values) p: 0,
    };
    for (final a in report.actions) {
      final sup = a.card.isDefenseCard || a.card.isHealCard;
      if (!sup) {
        totalActionDamageByPart[a.targetPart] =
            (totalActionDamageByPart[a.targetPart] ?? 0) + a.effectiveValue;
      }
    }

    for (final chain in report.chainCounts.values) {
      if (chain > _maxChain) {
        _maxChain = chain;
      }
    }

    setState(() {
      _isResolvingPlayback = true;
      _displayBossHpRatios
        ..clear()
        ..addAll(preRatios);
      _trailBossHpRatios
        ..clear()
        ..addAll(preRatios);
      _lastLogMessage = report.logs.last;
    });

    // 1. 아군 카드 순차 발동 연출 (카드 슬램 + 시전 -> 타격 순간 히트스톱/HP 실시간 차감/넉백 -> 바운스 데미지)
    final appliedActionDamageByPart = <BossPartType, int>{
      for (final p in BossPartType.values) p: 0,
    };
    for (final action in report.actions) {
      if (!mounted) return;

      final vfxKind = CombatVfxPainter.fromCard(action.card);
      final motionType = CombatVfxPainter.resolveMotionType(action.card);
      final castOrigin = _castOriginForJob(action.job);
      final targetOrigin = _vfxOriginForAction(action, castOrigin);
      final isSupport = action.card.isDefenseCard || action.card.isHealCard;
      final isWeak = !isSupport && action.attrMultiplier >= 2.0;
      final String attackLabel = action.destroyedPart
          ? '-${action.effectiveValue} BREAK!'
          : (action.isCritical
              ? '-${action.effectiveValue} CRIT!${action.isAoe ? ' AOE' : ''}'
              : (isWeak
                  ? '-${action.effectiveValue} WEAK!${action.isAoe ? ' AOE' : ''}'
                  : '-${action.effectiveValue}${action.isAoe ? ' AOE' : ''}'));

      if (action.card.isDefenseCard) {
        unawaited(SoundService().playSfx(SfxType.buff));
      } else if (action.card.isHealCard) {
        unawaited(SoundService().playSfx(SfxType.heal));
      } else if (action.destroyedPart) {
        unawaited(SoundService().playSfx(SfxType.partBreak));
      } else if (action.card.isDebuffCard) {
        unawaited(SoundService().playSfx(SfxType.debuff));
      } else if (isWeak || action.isCritical) {
        unawaited(SoundService().playSfx(SfxType.crit));
      } else {
        unawaited(SoundService().playSfx(SfxType.attack));
      }

      setState(() {
        _playbackAction = action;
        _bossAttackBanner = null;
        _activeVfxKind = vfxKind;
        _activeMotionType = motionType;
        _activeVfxAttr = action.card.attribute;
        _activeCastOrigin = castOrigin;
        _activeVfxOrigin = targetOrigin;
        _vfxTargetPart = isSupport ? null : action.targetPart;
        _isHitStopActive = false;
        _floatingNumber = FloatingCombatNumber(
          text: action.card.isDefenseCard
              ? '+${action.effectiveValue} DEF'
              : (action.card.isHealCard
                  ? '+${action.effectiveValue} HP'
                  : attackLabel),
          color: action.card.isDefenseCard
              ? Colors.lightBlueAccent
              : (action.card.isHealCard
                  ? Colors.greenAccent
                  : (isWeak || action.destroyedPart || action.isCritical
                      ? Colors.amberAccent
                      : Colors.white)),
          alignment: isSupport
              ? _supportAlignmentForJob(action.job)
              : _alignmentForBossPart(action.targetPart),
          isWeak: isWeak || action.destroyedPart || action.isCritical,
        );
      });

      final baseDurationMs = (motionType == CombatMotionType.magicHeavySp ||
              motionType == CombatMotionType.physicalHeavy ||
              motionType == CombatMotionType.healSp)
          ? 430
          : (motionType == CombatMotionType.standardVfx ? 340 : 380);
      final durationMs = _scaledMs(baseDurationMs);
      _vfxController.duration = Duration(milliseconds: durationMs);
      final vfxFuture = _vfxController.forward(from: 0);

      if (isSupport) {
        await vfxFuture;
      } else {
        // 선차징 후 타격 적중 시점에 히트스톱 + HP 게이지 즉시 차감 + 보스 넉백 + 강진동
        final impactMs = _scaledMs(155);
        await Future.delayed(Duration(milliseconds: impactMs));
        if (!mounted) return;

        final part = action.targetPart;
        final maxHp = math.max(1, _engine.boss.getPart(part).maxHp);
        final actualTotalLoss = (preHps[part]! - postHps[part]!).clamp(0, maxHp);
        final denom = math.max(1, totalActionDamageByPart[part] ?? 1);
        appliedActionDamageByPart[part] =
            (appliedActionDamageByPart[part] ?? 0) + action.effectiveValue;
        final ratioApplied =
            (appliedActionDamageByPart[part]! / denom).clamp(0.0, 1.0);
        simulatedHps[part] = preHps[part]! - (actualTotalLoss * ratioApplied).round();
        final newRatio = action.destroyedPart
            ? 0.0
            : (simulatedHps[part]! / maxHp).clamp(0.0, 1.0);

        setState(() {
          _displayBossHpRatios[part] = newRatio;
          _isHitStopActive = true;
        });
        _shakeController.forward(from: 0);

        // 짧은 히트 스톱 정지감 후 잔상 게이지가 따라 내려감
        final hitStopMs = _scaledMs(45);
        await Future.delayed(Duration(milliseconds: hitStopMs));
        if (!mounted) return;
        setState(() {
          _isHitStopActive = false;
          _trailBossHpRatios[part] = newRatio;
        });

        await vfxFuture;
      }
    }

    // 2. 적 턴 시작 -> 보스 반격 연출 -> 적 턴 종료
    if (mounted && report.bossPatternName.isNotEmpty) {
      setState(() {
        _playbackAction = null;
        _floatingNumber = null;
      });
      await _flashPhaseBanner(
        'ENEMY TURN START',
        '적 턴 시작 · ${_engine.boss.name}',
        Colors.redAccent,
        durationMs: 280,
      );
      if (!mounted) return;

      unawaited(SoundService().playSfx(SfxType.bossHit));
      _vfxController.duration = Duration(milliseconds: _scaledMs(380));
      setState(() {
        _playbackAction = null;
        _bossAttackBanner =
            '${report.bossPatternName} (${report.bossAttackKind.label})';
        _activeVfxKind = CombatVfxKind.bossStrike;
        _activeMotionType = CombatMotionType.standardVfx;
        _activeVfxOrigin = const Offset(110, 360);
        _vfxTargetPart = BossPartType.body;
        _isHitStopActive = false;
        _displayBossHpRatios.clear();
        _trailBossHpRatios.clear();
        _floatingNumber = FloatingCombatNumber(
          text: report.bossActualDamage > 0
              ? '-${report.bossActualDamage}${report.isBossAoe ? ' ALL' : ''}'
              : 'BLOCKED!',
          color: report.bossActualDamage > 0
              ? Colors.redAccent
              : Colors.lightBlueAccent,
          alignment: const Alignment(-0.68, 0.25),
          isWeak: report.bossActualDamage > 0,
        );
      });

      _shakeController.forward(from: 0);
      await _vfxController.forward(from: 0);
      if (!mounted) return;

      setState(() {
        _bossAttackBanner = null;
        _floatingNumber = null;
      });
      if (report.gimmickBannerTitle != null &&
          report.gimmickBannerSubtitle != null) {
        await _flashPhaseBanner(
          report.gimmickBannerTitle!,
          report.gimmickBannerSubtitle!,
          Colors.cyanAccent,
          durationMs: 550,
        );
        if (!mounted) return;
      }
      await _flashPhaseBanner(
        'ENEMY TURN END',
        '적 턴 종료',
        Colors.deepPurpleAccent,
      );
    }

    if (!mounted) return;

    setState(() {
      _isResolvingPlayback = false;
      _playbackAction = null;
      _bossAttackBanner = null;
      _activeVfxKind = null;
      _activeMotionType = CombatMotionType.standardVfx;
      _vfxTargetPart = null;
      _isHitStopActive = false;
      _displayBossHpRatios.clear();
      _trailBossHpRatios.clear();
      _floatingNumber = null;
    });

    _completeTurnTransition(report);
    if (mounted && report.status == CombatStatus.inProgress) {
      unawaited(
        _flashPhaseBanner(
          'PLAYER TURN START',
          '제 ${_engine.turnNumber} 턴 · 아군 턴 시작',
          Colors.cyanAccent,
          durationMs: 320,
        ),
      );
    }
  }

  /// 카드를 사용한 아군/플레이어의 좌측 컬럼 내 화면 top 위치 (컷인 배너 배치용)
  double _cutInTopForJob(JobClass job) {
    if (job == _currentControlJob) {
      return 402.0; // 좌측 하단 조작 캐릭터 패널 상단 우측 (손패 위)
    }
    final allyOrder =
        JobClass.values.where((j) => j != _currentControlJob).toList();
    final idx = allyOrder.indexOf(job);
    if (idx < 0) return 170.0;
    // 각 동료 슬롯: top=52 + idx*(82+7) -> 슬롯 중앙 높이에 맞춰 배치
    return 52.0 + idx * 89.0 + 11.0;
  }

  /// 카드를 사용한 아군/플레이어의 시전 원점 (차징 섬광 및 지원 이펙트 기준점)
  Offset _castOriginForJob(JobClass job) {
    if (job == _currentControlJob) {
      return const Offset(260, 434);
    }
    final allyOrder =
        JobClass.values.where((j) => j != _currentControlJob).toList();
    final idx = allyOrder.indexOf(job);
    if (idx < 0) return const Offset(260, 225);
    return Offset(260, 52.0 + idx * 89.0 + 41.0);
  }

  /// 지원(방어/치유) 플로팅 수치 정렬 좌표 (카드를 사용한 아군 위치 기준)
  Alignment _supportAlignmentForJob(JobClass job) {
    final castOrigin = _castOriginForJob(job);
    final alignY = ((castOrigin.dy / 720.0) * 2.0 - 1.0).clamp(-0.85, 0.75);
    return Alignment(-0.52, alignY);
  }

  Offset _vfxOriginForAction(CardActionResult action, Offset castOrigin) {
    if (action.card.isDefenseCard || action.card.isHealCard) {
      return castOrigin;
    }
    switch (action.targetPart) {
      case BossPartType.weapon:
        return const Offset(480, 280);
      case BossPartType.body:
        return const Offset(720, 270);
      case BossPartType.shield:
        return const Offset(960, 280);
    }
  }

  Alignment _alignmentForBossPart(BossPartType part) {
    switch (part) {
      case BossPartType.weapon:
        return const Alignment(-0.24, -0.25);
      case BossPartType.body:
        return const Alignment(0.14, -0.28);
      case BossPartType.shield:
        return const Alignment(0.52, -0.25);
    }
  }

  /// 턴 연출 완료 후 즉시 전투 종료 판정 또는 다음 턴 진행
  void _completeTurnTransition(CombatTurnReport report) {
    if (!mounted) return;

    // 전투 종료 판정 확인
    if (_engine.combatStatus != CombatStatus.inProgress) {
      final isWin = _engine.combatStatus == CombatStatus.victory;
      SoundService().stopBgm();
      SoundService().playSfx(
        isWin ? SfxType.victory : SfxType.defeat,
      );

      if (isWin && !widget.isTutorialMode) {
        final rank = report.turnNumber <= 5
            ? 'S RANK'
            : (report.turnNumber <= 7 ? 'A RANK' : 'B RANK');
        GameSaveService().recordClear(
          bossIdKey: widget.bossId.name,
          rank: rank,
          turns: report.turnNumber,
        );
      }

      final destroyedParts = (_engine.boss.weapon.isDestroyed ? 1 : 0) +
          (_engine.boss.shield.isDestroyed ? 1 : 0);

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ResultScreen(
            isVictory: isWin,
            totalTurns: report.turnNumber,
            destroyedParts: destroyedParts,
            maxChain: _maxChain,
            equippedDecks: widget.equippedDecks,
            playerJob: _mainPlayerJob,
            bossId: widget.bossId,
          ),
        ),
      );
      return;
    }

    setState(() {
      _selectedEnemyTarget = null;
      _selectedAllyTarget = null;
      _pendingTargetCard = null;
      final drawNote = report.turnDrawBonus > 0
          ? ' | 🃏 드로우 +${report.turnDrawBonus}'
          : '';
      _lastLogMessage =
          '제 ${report.turnNumber}턴 완료 · 피해 ${report.totalDamageDealt} / 반격 -${report.bossActualDamage}$drawNote';
      if (widget.isTutorialMode && _engine.turnNumber <= 4) {
        _isAutoAi = true;
        _currentControlJob = _tutorialFocusJob;
        _tutorialDialogueStep = 0;
        _showTutorialCenterOverlay = true;
      }
      if (_isAutoAi) {
        _engine.autoSelectAllAI(playerJob: _currentControlJob);
      }
    });

    // 광폭화 발동/격화 알림 체크
    _checkAndShowEnrageNotification();
  }

  /// 광폭화 시작/격화 시 알림 출력
  void _checkAndShowEnrageNotification() {
    if (!mounted) return;
    if (_engine.justTriggeredEnrage) {
      _engine.justTriggeredEnrage = false;
      _showEnrageNoticeDialog();
    } else if (_engine.enrageLevelUp) {
      _engine.enrageLevelUp = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.red.shade900,
          content: Row(
            children: [
              const Icon(Icons.local_fire_department, color: Colors.orangeAccent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '🔥 보스 광폭화 ${_engine.boss.enrageStack}단계 진입! (공격력 +${_engine.boss.enrageStack * 20}%, 다음 광폭화: ${_engine.nextEnrageTurn}턴)',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  /// 보스 광폭화 시작 시 화면 중앙에 출력되는 주의 알림 및 상세 설명 다이얼로그
  void _showEnrageNoticeDialog() {
    SoundService().playSfx(SfxType.enrageAlarm);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF241416),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(
              color: Colors.redAccent,
              width: 2.0,
            ),
          ),
          title: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 26),
              SizedBox(width: 8),
              Text(
                '주의. 광폭화가 시작합니다!',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  shadows: [
                    Shadow(color: Colors.red, blurRadius: 8),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(
                    '보스 [${_engine.boss.name}]이(가) 분노하여 광폭화 상태에 돌입했습니다!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade900),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('🔥 ', style: TextStyle(fontSize: 13)),
                          Expanded(
                            child: Text(
                              '광폭화 효과:\n보스의 공격력이 즉시 +20% 상승하며, 이후 2~3턴 간격으로 공격력이 20%씩 추가 중첩됩니다.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('🛡️ ', style: TextStyle(fontSize: 13)),
                          Expanded(
                            child: Text(
                              '대응 가이드:\n부호의 방어막과 도적의 공격력 감소 디버프로 일격을 버텨내고, 속성 체인 공격을 집중하여 신속하게 격파하세요!',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text(
                '확인',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final boss = _engine.boss;
    final nextPattern = boss.getPatternForTurn(_engine.turnNumber);
    final controlledMember = _engine.party[_currentControlJob]!;
    final allyMembers = JobClass.values
        .where((j) => j != _currentControlJob)
        .map((j) => _engine.party[j]!)
        .toList();
    final chainCounts = _engine.currentChainCounts;
    final pendingDrawBonus = _engine.currentPendingDrawBonus;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1320),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_vfxController, _shakeController]),
          builder: (context, child) {
            final shakeT = _shakeController.value;
            final amp = (_playbackAction?.destroyedPart == true)
                ? 13.0
                : ((_activeMotionType == CombatMotionType.magicHeavySp ||
                        _activeMotionType == CombatMotionType.physicalHeavy)
                    ? 10.0
                    : 7.0);
            final shakeDx = shakeT > 0 && shakeT < 1
                ? math.sin(shakeT * math.pi * 6) * (1.0 - shakeT) * amp
                : 0.0;
            final hitStopDy = _isHitStopActive ? 2.5 : 0.0;
            return Transform.translate(
              offset: Offset(shakeDx, hitStopDy),
              child: child,
            );
          },
          child: Stack(
            children: [
              // ==========================================
              // [배경] 동화형 올트리트 보스 2D 스테이지 (히트스톱 · 백색 플래시 · 넉백 + 줌 연출)
              // ==========================================
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _vfxController,
                  builder: (context, _) {
                    final t = _vfxController.value;
                    // 타격 순간(0.42~0.85) 보스 백색 히트 플래시 + 넉백 + 압축 반동
                    double hitFlash = 0.0;
                    double knockDx = 0.0;
                    double knockScale = 1.0;
                    if (_vfxTargetPart != null && _playbackAction != null && t >= 0.38) {
                      final hitP = ((t - 0.38) / 0.50).clamp(0.0, 1.0);
                      final hitWave = math.sin(hitP * math.pi).clamp(0.0, 1.0);
                      final heavyMult =
                          (_activeMotionType == CombatMotionType.magicHeavySp ||
                                  _activeMotionType == CombatMotionType.physicalHeavy ||
                                  _playbackAction!.destroyedPart)
                              ? 1.45
                              : 1.0;
                      hitFlash = _isHitStopActive ? 1.0 : hitWave * 0.78;
                      knockDx = (_vfxTargetPart == BossPartType.weapon ? -12.0 : 15.0) *
                          hitWave *
                          heavyMult;
                      knockScale = 1.0 - 0.045 * hitWave * heavyMult;
                    } else if (_vfxController.isAnimating) {
                      hitFlash = (1.0 - t) * 0.45;
                    }

                    double camScale = 1.0;
                    final zoomAmount = (_activeMotionType == CombatMotionType.magicHeavySp ||
                            _activeMotionType == CombatMotionType.physicalHeavy)
                        ? 0.18
                        : ((_activeMotionType == CombatMotionType.physicalLight ||
                                _activeMotionType == CombatMotionType.magicLight ||
                                _activeMotionType == CombatMotionType.debuff)
                            ? 0.13
                            : 0.0);
                    if (zoomAmount > 0 &&
                        _vfxTargetPart != null &&
                        t >= 0.20 &&
                        t <= 0.92) {
                      final zoomP = ((t - 0.20) / 0.72).clamp(0.0, 1.0);
                      camScale = 1.0 + zoomAmount * math.sin(zoomP * math.pi);
                    }
                    final panAlignment = _vfxTargetPart == BossPartType.weapon
                        ? const Alignment(-0.22, -0.1)
                        : (_vfxTargetPart == BossPartType.shield
                            ? const Alignment(0.28, -0.08)
                            : const Alignment(0.10, -0.05));
                    return Transform.scale(
                      scale: camScale,
                      alignment: panAlignment,
                      child: OltriteBossStage(
                        boss: boss,
                        highlightedPart: _vfxTargetPart,
                        hitFlashProgress: hitFlash,
                        knockbackDx: knockDx,
                        knockbackScale: knockScale,
                      ),
                    );
                  },
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                      stops: const [0.0, 0.14, 0.64, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            // 좌측 파티원 포트레이트 가독성 비네팅
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 215,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.48),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 보스 본체/좌우 부위 직접 터치 타겟 영역 (콩나무[좌] · 본체[중] · 하프[우])
            Positioned(
              left: 206,
              right: 16,
              top: 148,
              bottom: 256,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => _selectTargetPart(BossPartType.weapon),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => _selectTargetPart(BossPartType.body),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => _selectTargetPart(BossPartType.shield),
                    ),
                  ),
                ],
              ),
            ),

            // ==========================================
            // [1] 최상단 HUD 바 (턴 / 광폭화 / 체인 / 모드 토글)
            // ==========================================
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 44,
              child: Container(
                color: Colors.black.withValues(alpha: 0.72),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade900,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.amber, width: 0.8),
                      ),
                      child: Text(
                        'TURN ${_engine.turnNumber}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: boss.enrageStack > 0
                            ? Colors.red.shade900
                            : Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: boss.enrageStack > 0
                              ? Colors.redAccent
                              : Colors.grey.shade700,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text('🔥 ', style: TextStyle(fontSize: 11)),
                          Text(
                            boss.enrageStack > 0
                                ? '광폭화 ${boss.enrageStack}스택 (+${(boss.enrageStack * 20)}%)'
                                : '광폭화 0스택 (7턴 시작)',
                            style: TextStyle(
                              color: boss.enrageStack > 0
                                  ? Colors.redAccent.shade100
                                  : Colors.white70,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        boss.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          shadows: [Shadow(blurRadius: 4)],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      children: CardAttribute.values.map((attr) {
                        final count = chainCounts[attr] ?? 0;
                        final isChainActive = count >= 2;
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isChainActive
                                ? _getAttributeColor(attr)
                                : Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: isChainActive
                                  ? Colors.white
                                  : Colors.white24,
                            ),
                          ),
                          child: Text(
                            '${attr.label} ${count}C${isChainActive ? ' x${CombatEngine.getChainMultiplier(count)}' : ''}',
                            style: TextStyle(
                              color: isChainActive ? Colors.white : Colors.white54,
                              fontWeight: isChainActive
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 9.5,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Text(
                          _isTutorialAiLocked
                              ? 'AI 튜토리얼 (1~4T)'
                              : (_isAutoAi ? 'AI 자동 모드' : 'Manual 수동 모드'),
                          style: TextStyle(
                            color: _isTutorialAiLocked
                                ? Colors.amberAccent
                                : (_isAutoAi ? Colors.amber : Colors.cyanAccent),
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Switch(
                          key: const Key('battle_ai_mode_switch'),
                          value: _isAutoAi,
                          activeThumbColor: Colors.amber,
                          inactiveThumbColor: Colors.cyanAccent,
                          inactiveTrackColor: Colors.grey.shade800,
                          onChanged: _isTutorialAiLocked ? null : _toggleAiMode,
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: '전투 연출 속도 전환 (x1 / x1.5 / x2)',
                          child: InkWell(
                            key: const Key('battle_speed_button'),
                            onTap: _cycleBattleSpeed,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade900.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.amberAccent),
                              ),
                              child: Text(
                                _battleSpeedLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Tooltip(
                          message: '사운드 세부 설정 (BGM / SFX 볼륨)',
                          child: InkWell(
                            key: const Key('sound_toggle_button'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () async {
                              await showSoundSettingsDialog(context);
                              if (mounted) setState(() {});
                            },
                            child: Container(
                              height: 28,
                              width: 28,
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: SoundService().sfxEnabled
                                      ? Colors.amber.withValues(alpha: 0.65)
                                      : Colors.white24,
                                ),
                              ),
                              child: Icon(
                                (SoundService().sfxEnabled || SoundService().bgmEnabled)
                                    ? Icons.volume_up
                                    : Icons.volume_off,
                                color: (SoundService().sfxEnabled || SoundService().bgmEnabled)
                                    ? Colors.amberAccent
                                    : Colors.white54,
                                size: 15,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: '초보자 튜토리얼 / 조작 가이드',
                          child: InkWell(
                            key: const Key('battle_tutorial_button'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              SoundService().playSfx(SfxType.click);
                              showTcgTutorialDialog(context);
                            },
                            child: Container(
                              height: 28,
                              width: 28,
                              decoration: BoxDecoration(
                                color: Colors.indigo.shade900.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.cyanAccent.withValues(alpha: 0.75),
                                ),
                              ),
                              child: const Icon(
                                Icons.help_outline,
                                color: Colors.cyanAccent,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          height: 28,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent.shade100,
                              backgroundColor: Colors.red.shade900.withValues(alpha: 0.45),
                              side: BorderSide(
                                color: Colors.redAccent.withValues(alpha: 0.75),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: _isResolvingPlayback ? null : _confirmRetreat,
                            icon: const Icon(Icons.exit_to_app, size: 14),
                            label: const Text(
                              '후퇴',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ==========================================
            // [2] 상단 중앙 — 원작 1+2 배열 보스 체력바 (클릭으로 부위 선택)
            // ==========================================
            Positioned(
              left: 206,
              right: 16,
              top: 48,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1행: 중앙 본체 보라색 긴 체력바 (원작 상단 메인 바)
                  Center(
                    child: SizedBox(
                      width: 470,
                      child: _buildOriginalBossHpBar(
                        boss.body,
                        isMainBody: true,
                      ),
                    ),
                  ),
                  // 2행: 좌(무기) · 우(방패) 초록 체력바 (단일 보스는 생략)
                  if (!boss.isSinglePart) ...[
                    const SizedBox(height: 4),
                    Center(
                      child: SizedBox(
                        width: 680,
                        child: Row(
                          children: [
                            Expanded(
                              child: _buildOriginalBossHpBar(boss.weapon),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: _buildOriginalBossHpBar(boss.shield),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade900.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: Colors.orangeAccent.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Text(
                          nextPattern.summary,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.60),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          boss.isSinglePart
                              ? '단일 보스전 · 보스 체력바를 클릭해 타겟을 지정하세요'
                              : '체력바를 터치하여 공격 부위를 지정하세요',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.amber.shade200,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_engine.partyBuffs.isNotEmpty || _engine.bossDebuffs.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _buildBattleStatusEffectsBar(),
                  ],
                ],
              ),
            ),

            // ==========================================
            // [2.5] 우측 상단 원작 스타일 속성 상성 이미지 다이어그램
            // ==========================================
            const Positioned(
              right: 16,
              top: 52,
              child: AttributeAffinityChart(
                key: Key('attribute_affinity_chart'),
                size: 62,
              ),
            ),

            // ==========================================
            // [3] 좌측 상~중단 — 아군 3인 세로 배치 (원작 좌측 NPC 컬럼)
            // ==========================================
            Positioned(
              left: 12,
              top: 52,
              width: 184,
              child: Column(
                children: allyMembers
                    .map(_buildAllyPortraitSlot)
                    .toList(),
              ),
            ),

            // ==========================================
            // [4] 좌측 하단 — 현재 조작 아서 대형 포트레이트 & HP 바
            // ==========================================
            Positioned(
              left: 12,
              bottom: 10,
              width: 184,
              height: 204,
              child: _buildActivePlayerPanel(controlledMember),
            ),

            // ==========================================
            // [5] 하단 중앙 — 5장 손패 카드 + 하단 AP 크리스탈 바
            // ==========================================
            Positioned(
              left: 206,
              right: 194,
              bottom: 10,
              height: 244,
              child: Column(
                children: [
                  // 5장 손패 슬롯
                  Expanded(
                    child: Row(
                      children: List.generate(CombatEngine.maxHandSize, (index) {
                        final card = index < controlledMember.hand.length
                            ? controlledMember.hand[index]
                            : null;

                        return Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            child: card == null
                                ? _buildEmptyCardSlot()
                                : _buildHandCard(card, controlledMember),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // 원작 하단 AP 게이지 & 드로우 바
                  _buildApGaugeBar(controlledMember, pendingDrawBonus),
                ],
              ),
            ),

            // ==========================================
            // [6] 우측 하단 — 턴 종료(정산) 버튼 & 전투 로그
            // ==========================================
            Positioned(
              right: 12,
              bottom: 10,
              width: 172,
              height: 244,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: double.infinity,
                    height: 82,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Center(
                      child: Text(
                        _lastLogMessage,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 84,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2FA827),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(
                            color: Color(0xFF9EFF7A),
                            width: 2,
                          ),
                        ),
                        elevation: 6,
                      ),
                      onPressed: _isResolvingPlayback ? null : _resolveTurn,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.flash_on, size: 22),
                          const SizedBox(height: 2),
                          Text(
                            _isResolvingPlayback ? '전투 진행 중...' : '전투개시',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ==========================================
            // [6.4] 아군/적 타겟 선택 안내 배너 (버프·힐 아군 선택 / 공격·디버프 적 선택)
            // ==========================================
            if (_pendingTargetCard != null && !_isResolvingPlayback)
              Positioned(
                left: 240,
                right: 224,
                top: 156,
                child: Container(
                  key: const Key('target_selection_prompt'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _isWaitingForAllyTarget
                        ? const Color(0xEE0D2A24)
                        : const Color(0xEE2B1214),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _isWaitingForAllyTarget
                          ? Colors.greenAccent
                          : Colors.amberAccent,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.7),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isWaitingForAllyTarget
                            ? Icons.healing
                            : Icons.gps_fixed,
                        color: _isWaitingForAllyTarget
                            ? Colors.greenAccent
                            : Colors.amberAccent,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isWaitingForAllyTarget
                              ? '[${_pendingTargetCard!.name}] 적용할 아군을 좌측에서 클릭해 선택하세요!'
                              : '[${_pendingTargetCard!.name}] 공격할 적(보스) 체력바를 클릭해 선택하세요!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          SoundService().playSfx(SfxType.click);
                          setState(() => _pendingTargetCard = null);
                        },
                        child: const Text(
                          '취소',
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // ==========================================
            // [6.3] 원작 스타일 전체 타겟(ALL) 오버레이 (좌측 아군 ALL · 중앙 적 ALL)
            // ==========================================
            if (_isWaitingForAllAllyTarget && !_isResolvingPlayback)
              Positioned(
                left: 10,
                top: 220,
                child: _buildAllyAllTargetOverlay(),
              ),
            if (_isWaitingForAllEnemyTarget && !_isResolvingPlayback)
              Positioned(
                left: 206,
                right: 16,
                top: 175,
                child: Center(child: _buildEnemyAllTargetOverlay()),
              ),

            // ==========================================
            // [6.4] 실전 전투 튜토리얼 1~4턴 가이드 & 5턴 자유 전환 배너
            // ==========================================
            if (widget.isTutorialMode &&
                !_isResolvingPlayback &&
                !_showTutorialCenterOverlay &&
                (_engine.turnNumber <= 4 || !_tutorialFreePlayNoticeDismissed))
              Positioned(
                left: 220,
                right: 204,
                bottom: 260,
                child: _buildTutorialBattleGuideBanner(),
              ),

            // ==========================================
            // [6.45] 실전 전투 튜토리얼 화면 중앙 적 정보 + 지정 카드 안내 오버레이
            // ==========================================
            if (widget.isTutorialMode &&
                _showTutorialCenterOverlay &&
                !_isResolvingPlayback &&
                _engine.turnNumber <= 4)
              Positioned.fill(
                child: _buildTutorialCenterOverlay(),
              ),

            // ==========================================
            // [6.5] 첫 전투 초보자 핵심 조작 가이드 배너
            // ==========================================
            if (_showBattleGuideBanner && !_isResolvingPlayback)
              Positioned(
                left: 220,
                right: 204,
                bottom: 260,
                child: Container(
                  key: const Key('battle_first_guide_banner'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xEB101726),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.cyanAccent.withValues(alpha: 0.85),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.65),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.school,
                        color: Colors.cyanAccent,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '첫 전투 조작 가이드 (${_battleGuideStep + 1}/${_battleGuideMessages.length})',
                              style: const TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _battleGuideMessages[_battleGuideStep],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_battleGuideStep < _battleGuideMessages.length - 1)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.cyanAccent,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: const Size(52, 28),
                          ),
                          onPressed: () {
                            SoundService().playSfx(SfxType.click);
                            setState(() {
                              _battleGuideStep++;
                            });
                          },
                          child: const Text(
                            '다음 팁',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        )
                      else
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: const Size(52, 28),
                          ),
                          onPressed: () {
                            SoundService().playSfx(SfxType.click);
                            setState(() {
                              _showBattleGuideBanner = false;
                            });
                            GameSaveService().markBattleTipSeen();
                          },
                          child: const Text(
                            '확인 완료',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.amberAccent,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(44, 28),
                        ),
                        onPressed: () {
                          SoundService().playSfx(SfxType.click);
                          showTcgTutorialDialog(context);
                        },
                        child: const Text(
                          '전체 가이드',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white60,
                          size: 16,
                        ),
                        onPressed: () {
                          SoundService().playSfx(SfxType.click);
                          setState(() {
                            _showBattleGuideBanner = false;
                          });
                          GameSaveService().markBattleTipSeen();
                        },
                      ),
                    ],
                  ),
                ),
              ),

            // ==========================================
            // [7] 실시간 전투 VFX + 컷인 배너 + 플로팅 수치 오버레이
            // ==========================================
            if (_activeVfxKind != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vfxController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: CombatVfxPainter(
                          kind: _activeVfxKind!,
                          progress: _vfxController.value,
                          origin: _activeVfxOrigin,
                          castOrigin: _activeCastOrigin,
                          motionType: _activeMotionType,
                          attribute: _activeVfxAttr,
                        ),
                      );
                    },
                  ),
                ),
              ),

            // ==========================================
            // [7.5] 화면 중앙 턴 페이즈 전환 알림 배너 (원작 스타일)
            // ==========================================
            if (_phaseBannerTitle != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      key: const Key('turn_phase_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.86),
                            Colors.black.withValues(alpha: 0.90),
                            Colors.black.withValues(alpha: 0.86),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.18, 0.5, 0.82, 1.0],
                        ),
                        border: Border.symmetric(
                          horizontal: BorderSide(
                            color: _phaseBannerColor.withValues(alpha: 0.85),
                            width: 2,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _phaseBannerTitle!,
                            style: TextStyle(
                              color: _phaseBannerColor,
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3.0,
                              shadows: const [
                                Shadow(blurRadius: 10),
                              ],
                            ),
                          ),
                          if (_phaseBannerSubtitle != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              _phaseBannerSubtitle!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            if (_playbackAction != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vfxController,
                    builder: (context, child) {
                      final t = _vfxController.value;
                      final fadeIn = (t / 0.18).clamp(0.0, 1.0);
                      final fadeOut = t > 0.85
                          ? (1.0 - (t - 0.85) / 0.15).clamp(0.0, 1.0)
                          : 1.0;
                      return Opacity(
                        opacity: (fadeIn * fadeOut).clamp(0.0, 1.0),
                        child: child,
                      );
                    },
                    child: _buildOriginalCinematicCutIn(_playbackAction!),
                  ),
                ),
              ),

            if (_playbackAction != null)
              Positioned(
                key: const Key('skill_cutin_positioned'),
                left: 204,
                top: _cutInTopForJob(_playbackAction!.job),
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vfxController,
                    builder: (context, child) {
                      final t = _vfxController.value;
                      final slideIn = (t / 0.22).clamp(0.0, 1.0);
                      final slamScale = t < 0.22
                          ? 1.26 - 0.26 * Curves.easeOutBack.transform(slideIn).clamp(0.0, 1.2)
                          : 1.0;
                      final slideX = -18.0 * (1.0 - Curves.easeOut.transform(slideIn));
                      if (_activeMotionType == CombatMotionType.magicHeavySp ||
                          _activeMotionType == CombatMotionType.healSp) {
                        final zoomPhase = (t / 0.42).clamp(0.0, 1.0);
                        final spScale = t < 0.42
                            ? 1.0 + 0.13 * math.sin(zoomPhase * math.pi)
                            : 1.0;
                        return Transform.translate(
                          offset: Offset(slideX, 0),
                          child: Transform.scale(
                            scale: slamScale * spScale,
                            child: child,
                          ),
                        );
                      }
                      if (_activeMotionType != CombatMotionType.physicalLight &&
                          _activeMotionType != CombatMotionType.physicalHeavy) {
                        return Transform.translate(
                          offset: Offset(slideX, 0),
                          child: Transform.scale(scale: slamScale, child: child),
                        );
                      }
                      final jumpPhase = (t / 0.36).clamp(0.0, 1.0);
                      final hopY = t < 0.36 ? -12.0 * math.sin(jumpPhase * math.pi) : 0.0;
                      final hopScale = t < 0.36 ? 1.0 + 0.06 * math.sin(jumpPhase * math.pi) : 1.0;
                      return Transform.translate(
                        offset: Offset(slideX, hopY),
                        child: Transform.scale(
                          scale: slamScale * hopScale,
                          child: child,
                        ),
                      );
                    },
                    child: _buildSkillCutInBanner(_playbackAction!),
                  ),
                ),
              ),

            if (_playbackAction != null &&
                _activeMotionType != CombatMotionType.standardVfx &&
                _floatingNumber != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vfxController,
                    builder: (context, _) {
                      return Align(
                        alignment: Alignment(
                          _floatingNumber!.alignment.x,
                          (_floatingNumber!.alignment.y - 0.14).clamp(-0.9, 0.9),
                        ),
                        child: CombatMotionCalloutBanner(
                          motionType: _activeMotionType,
                          progress: _vfxController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),

            if (_bossAttackBanner != null)
              Positioned(
                left: 260,
                right: 220,
                top: 175,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade900.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amberAccent, width: 1.5),
                    ),
                    child: Text(
                      '⚠ $_bossAttackBanner',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),

            if (_floatingNumber != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vfxController,
                    builder: (context, _) {
                      final t = _vfxController.value;
                      final isAttack = _playbackAction != null &&
                          !(_playbackAction!.card.isDefenseCard ||
                              _playbackAction!.card.isHealCard);
                      final startAt = isAttack ? 0.36 : 0.10;
                      if (t < startAt) {
                        return const SizedBox.shrink();
                      }
                      final p = ((t - startAt) / (1.0 - startAt)).clamp(0.0, 1.0);
                      // 탄성 바운스 스케일 (0.55 -> 1.32 -> 1.0)
                      final popScale = p < 0.32
                          ? 0.55 + (p / 0.32) * 0.77
                          : 1.32 - ((p - 0.32) / 0.68) * 0.32;
                      final dy = -34.0 * Curves.easeOutCubic.transform(p);
                      final isBreak = _playbackAction?.destroyedPart == true;
                      return Align(
                        alignment: _floatingNumber!.alignment,
                        child: Transform.translate(
                          offset: Offset(0, dy),
                          child: Transform.scale(
                            scale: popScale,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isBreak)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 3),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFB71C1C),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: Colors.amberAccent,
                                        width: 1.4,
                                      ),
                                    ),
                                    child: const Text(
                                      'PART BREAK!!',
                                      style: TextStyle(
                                        color: Colors.amberAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.78),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _floatingNumber!.color,
                                      width: _floatingNumber!.isWeak ? 2.2 : 1.2,
                                    ),
                                    boxShadow: _floatingNumber!.isWeak
                                        ? [
                                            BoxShadow(
                                              color: _floatingNumber!.color
                                                  .withValues(alpha: 0.5),
                                              blurRadius: 10,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Text(
                                    _floatingNumber!.text,
                                    style: TextStyle(
                                      color: _floatingNumber!.color,
                                      fontSize: _floatingNumber!.isWeak ? 22 : 17,
                                      fontWeight: FontWeight.w900,
                                      shadows: const [
                                        Shadow(blurRadius: 6),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }

  /// 카드 발동 시 순차 컷인 배너 위젯 (대형 TCG 카드 프레임 + 체인/브레이크 배지)
  Widget _buildSkillCutInBanner(CardActionResult action) {
    final isChain = action.chainCount >= 2;
    final card = action.card;
    final attrColor = _getAttributeColor(card.attribute);
    final roleLabel = card.isDefenseCard
        ? '버프/방어'
        : (card.isHealCard ? '힐/지원' : (card.isDebuffCard ? '디버프' : '공격'));
    final valueText = card.isDefenseCard
        ? '🛡 +${action.effectiveValue} DEF'
        : (card.isHealCard
            ? '💚 +${action.effectiveValue} HP'
            : '⚔ ${action.effectiveValue}${action.isCritical ? ' CRIT!' : ''}');

    return Container(
      key: const Key('casting_card_showcase'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xEC101420),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: action.destroyedPart ? Colors.amberAccent : attrColor,
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: attrColor.withValues(alpha: 0.6),
            blurRadius: 16,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 대형 시전 카드 프리뷰 (원작 시전 카드 확인용)
          Container(
            width: 68,
            height: 88,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: attrColor, width: 2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ArtAssets.buildCardArtImage(card),
                  Positioned(
                    top: 2,
                    left: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.amberAccent, width: 0.8),
                      ),
                      child: Text(
                        'AP ${card.cost}',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      color: attrColor.withValues(alpha: 0.9),
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      child: Text(
                        '${card.attribute.label} · $roleLabel',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 270),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: action.job.color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${action.job.label} 시전 중',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (isChain) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${action.chainCount} CHAIN!!',
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  card.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(blurRadius: 4)],
                  ),
                ),
                if (card.effect.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    card.effect,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  valueText,
                  style: TextStyle(
                    color: Colors.amberAccent.shade200,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 좌측 상~중단: 동료 아서 세로 카드 (원작 좌측 NPC 슬롯 — 탭 시 조작 직업 전환)
  Widget _buildAllyPortraitSlot(PartyMemberState member) {
    final isAiControlled = _isAutoAi && member.job != _currentControlJob;
    final isCastingNow = _playbackAction?.job == member.job;
    final isSelectedAlly = _selectedAllyTarget == member.job;
    final highlightForAllyTarget = _isWaitingForAllyTarget && member.isAlive;

    return GestureDetector(
      key: Key('ally_slot_${member.job.name}'),
      onTap: () {
        if (_isWaitingForAllyTarget) {
          _selectAllyTarget(member.job);
          return;
        }
        setState(() {
          _mainPlayerJob = member.job;
          _currentControlJob = member.job;
          _pendingTargetCard = null;
          if (_isAutoAi) {
            _engine.clearSelection(member.job);
            _engine.autoSelectAllAI(playerJob: _currentControlJob);
          }
        });
      },
      child: Container(
        height: 82,
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: highlightForAllyTarget
              ? const Color(0xCC0D2E25)
              : Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: highlightForAllyTarget
                ? Colors.greenAccent
                : (isSelectedAlly
                    ? Colors.cyanAccent
                    : (isCastingNow
                        ? Colors.amberAccent
                        : member.job.color.withValues(alpha: 0.75))),
            width: (highlightForAllyTarget || isSelectedAlly || isCastingNow)
                ? 2.4
                : 1.2,
          ),
          boxShadow: (highlightForAllyTarget || isCastingNow)
              ? [
                  BoxShadow(
                    color: (highlightForAllyTarget
                            ? Colors.greenAccent
                            : Colors.amberAccent)
                        .withValues(alpha: 0.55),
                    blurRadius: 10,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // 직업 상반신 포트레이트
            Container(
              width: 52,
              height: 64,
              decoration: BoxDecoration(
                color: member.job.color.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: member.job.color, width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Image.asset(
                  ArtAssets.jobPortraitPath(member.job),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.75),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        member.job.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isAiControlled
                              ? Colors.cyan.shade900
                              : Colors.indigo.shade900,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isAiControlled
                                ? Colors.cyanAccent.withValues(alpha: 0.6)
                                : Colors.blueAccent,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          isAiControlled ? 'AI' : 'PLAYER',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  // 선택 예약 카드 미리보기
                  SizedBox(
                    height: 15,
                    child: member.selectedActions.isEmpty
                        ? const Text(
                            '대기중',
                            style: TextStyle(color: Colors.white38, fontSize: 9),
                          )
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: member.selectedActions.map((action) {
                                return Container(
                                  margin: const EdgeInsets.only(right: 3),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getAttributeColor(
                                      action.card.attribute,
                                    ),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    '${action.card.cost}C',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                  ),
                  // HP 바 + 수치
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: member.hpRatio,
                          minHeight: 6,
                          backgroundColor: Colors.black54,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            member.hpRatio > 0.4
                                ? Colors.greenAccent
                                : Colors.redAccent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${member.currentHp} / ${member.maxHp}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 좌측 하단: 현재 조작 아서 대형 포트레이트 & HP 패널
  Widget _buildActivePlayerPanel(PartyMemberState controlledMember) {
    final isCastingNow = _playbackAction?.job == controlledMember.job;
    final isSelectedAlly = _selectedAllyTarget == controlledMember.job;
    final highlightForAllyTarget =
        _isWaitingForAllyTarget && controlledMember.isAlive;

    return GestureDetector(
      key: Key('active_player_panel_${controlledMember.job.name}'),
      onTap: () {
        if (_isWaitingForAllyTarget || controlledMember.isAlive) {
          _selectAllyTarget(controlledMember.job);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: highlightForAllyTarget
              ? const Color(0xDD0D2E25)
              : Colors.black.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlightForAllyTarget
                ? Colors.greenAccent
                : (isSelectedAlly
                    ? Colors.cyanAccent
                    : (isCastingNow ? Colors.white : Colors.amber)),
            width: (highlightForAllyTarget || isCastingNow) ? 2.8 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: (highlightForAllyTarget
                      ? Colors.greenAccent
                      : (isCastingNow
                          ? Colors.amber
                          : controlledMember.job.color))
                  .withValues(
                alpha: (highlightForAllyTarget || isCastingNow) ? 0.65 : 0.35,
              ),
              blurRadius: (highlightForAllyTarget || isCastingNow) ? 16 : 12,
            ),
          ],
        ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              ArtAssets.jobPortraitPath(controlledMember.job),
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.88),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
            // 상단 직업명 & PLAYER 배지
            Positioned(
              top: 6,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: controlledMember.job.color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      controlledMember.job.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade900.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.amber, width: 0.8),
                    ),
                    child: const Text(
                      'PLAYER',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // 하단 HP 바 + AP 라벨
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (controlledMember.selectedActions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Wrap(
                        spacing: 3,
                        children: controlledMember.selectedActions.map((a) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: _getAttributeColor(a.card.attribute),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              '${a.card.cost}C',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${controlledMember.currentHp} / ${controlledMember.maxHp}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              shadows: [Shadow(blurRadius: 4)],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${controlledMember.job.label} AP',
                        style: TextStyle(
                          color: Colors.amber.shade200,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: controlledMember.hpRatio,
                      minHeight: 8,
                      backgroundColor: Colors.black54,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        controlledMember.hpRatio > 0.4
                            ? Colors.greenAccent
                            : Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  /// 하단 중앙 AP 크리스탈 게이지 바 (원작 AP 바 재현)
  Widget _buildApGaugeBar(
    PartyMemberState controlledMember,
    int pendingDrawBonus,
  ) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.75),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'AP ${controlledMember.currentAp} / ${controlledMember.maxAp}',
              style: const TextStyle(
                color: Colors.amber,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: List.generate(controlledMember.maxAp, (index) {
                final isFilled = index < controlledMember.currentAp;
                return Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFilled ? Colors.white : Colors.black54,
                    border: Border.all(
                      color: isFilled ? Colors.amber : Colors.white24,
                      width: 1.5,
                    ),
                    boxShadow: isFilled
                        ? [
                            BoxShadow(
                              color: Colors.amberAccent.withValues(alpha: 0.7),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                );
              }),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.blueGrey.shade900,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: pendingDrawBonus > 0
                    ? Colors.cyanAccent
                    : Colors.white24,
              ),
            ),
            child: Text(
              '다음 드로우 +${1 + pendingDrawBonus}',
              style: TextStyle(
                color: pendingDrawBonus > 0
                    ? Colors.cyanAccent
                    : Colors.white70,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 원작 스타일 보스 부위 체력바 (좌측 속성 구슬 + 보라/초록 게이지 + 클릭 선택)
  Widget _buildOriginalBossHpBar(
    BossPartModel part, {
    bool isMainBody = false,
  }) {
    final isSelectedTarget = _selectedEnemyTarget == part.type;
    final highlightForEnemyTarget =
        _isWaitingForEnemyTarget && !part.isDestroyed;
    final activeRatio = _displayBossHpRatios[part.type] ?? part.hpRatio;
    final trailRatio = _trailBossHpRatios[part.type] ?? activeRatio;
    final isDestroyed = activeRatio <= 0.0 || part.isDestroyed;
    final isHovered = _hoveredBossPart == part.type;
    final barColors = isMainBody
        ? [const Color(0xFFBA68C8), const Color(0xFF7B1FA2)]
        : [const Color(0xFF66BB6A), const Color(0xFF2E7D32)];

    return MouseRegion(
      cursor: isDestroyed ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) {
        if (_hoveredBossPart != part.type) {
          setState(() => _hoveredBossPart = part.type);
        }
      },
      onExit: (_) {
        if (_hoveredBossPart == part.type) {
          setState(() => _hoveredBossPart = null);
        }
      },
      child: GestureDetector(
        key: Key('boss_hp_bar_${part.type.name}'),
        onTap: () => _selectTargetPart(part.type),
        child: SizedBox(
          height: isMainBody ? 32 : 30,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              // 본체/부위 게이지 바 본체
              Container(
                margin: const EdgeInsets.only(left: 14),
                padding: const EdgeInsets.fromLTRB(18, 2, 8, 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.80),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: highlightForEnemyTarget
                        ? Colors.redAccent
                        : (isSelectedTarget
                            ? Colors.amber
                            : (isHovered
                                ? Colors.amberAccent.withValues(alpha: 0.85)
                                : (isDestroyed
                                    ? Colors.grey.shade700
                                    : Colors.grey.shade300
                                        .withValues(alpha: 0.85)))),
                    width: (highlightForEnemyTarget ||
                            isSelectedTarget ||
                            isHovered)
                        ? 2.4
                        : 1.2,
                  ),
                  boxShadow: (highlightForEnemyTarget || isSelectedTarget)
                      ? [
                          BoxShadow(
                            color: (highlightForEnemyTarget
                                    ? Colors.redAccent
                                    : Colors.amber)
                                .withValues(alpha: 0.7),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 지연 잔상 게이지 (피격 시 흰색·호박색 잔상이 0.34초간 따라 내려감) + 실제 HP 게이지
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: isMainBody ? 20 : 18,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: AnimatedFractionallySizedBox(
                              duration: const Duration(milliseconds: 340),
                              curve: Curves.easeOutCubic,
                              widthFactor: trailRatio.clamp(0.0, 1.0),
                              heightFactor: 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.9),
                                      Colors.amber.shade200,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: activeRatio.clamp(0.0, 1.0),
                              heightFactor: 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: isDestroyed
                                        ? [Colors.grey.shade800, Colors.grey.shade900]
                                        : barColors,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 게이지 위 정보 오버레이 (부위명 · 약점 · HP · TARGET)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                part.name,
                                style: TextStyle(
                                  color: isDestroyed ? Colors.grey : Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: isMainBody ? 11 : 10,
                                  shadows: const [
                                    Shadow(blurRadius: 4),
                                  ],
                                ),
                              ),
                              if (!isDestroyed) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 0.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '약점:${_getAttributeIcon(_getWeaknessAttribute(part.attribute))}${_getWeaknessAttribute(part.attribute).label}',
                                    style: TextStyle(
                                      color: Colors.amber.shade200,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isHovered)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.82),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: isDestroyed
                                      ? Colors.redAccent.withValues(alpha: 0.7)
                                      : Colors.amberAccent.withValues(alpha: 0.8),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                isDestroyed
                                    ? 'DESTROYED (0/${part.maxHp})'
                                    : '${part.currentHp} / ${part.maxHp} (${(part.hpRatio * 100).round()}%)',
                                style: TextStyle(
                                  color: isDestroyed
                                      ? Colors.redAccent
                                      : Colors.amberAccent,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else if (isDestroyed)
                            const Text(
                              'DESTROYED',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                shadows: [
                                  Shadow(blurRadius: 4),
                                ],
                              ),
                            ),
                          if (isSelectedTarget && !isDestroyed) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'TARGET',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 좌측 원작 스타일 속성 구슬 (Orb)
            Container(
              width: isMainBody ? 28 : 26,
              height: isMainBody ? 28 : 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.3, -0.3),
                  colors: [
                    Colors.white,
                    _getAttributeColor(part.attribute),
                    Colors.black87,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
                border: Border.all(
                  color: isSelectedTarget ? Colors.amber : Colors.white70,
                  width: isSelectedTarget ? 2 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _getAttributeColor(part.attribute)
                        .withValues(alpha: 0.7),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  _getAttributeIcon(part.attribute),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  // 빈 카드 슬롯 위젯
  Widget _buildEmptyCardSlot() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white10),
      ),
      child: const Center(
        child: Icon(Icons.crop_portrait, color: Colors.white12, size: 24),
      ),
    );
  }

  // 손패 카드 위젯
  Widget _buildHandCard(CardModel card, PartyMemberState member) {
    final isSelected = member.selectedActions.any((a) => a.card.id == card.id);
    final isPendingTarget = _pendingTargetCard?.id == card.id;
    final reqCard = widget.isTutorialMode &&
            _engine.turnNumber <= 4 &&
            member.job == _tutorialFocusJob
        ? _tutorialRequiredCardForTurn()
        : null;
    final isTutorialRequired = reqCard != null && reqCard.id == card.id && !isSelected;
    final targetPart = _engine.boss.getPart(_currentTargetPart);
    final attrMult = CombatEngine.getAttributeMultiplier(card.attribute, targetPart.attribute);
    final canAfford = isSelected || member.currentAp >= card.cost;

    return GestureDetector(
      onTap: () => _onCardTap(card),
      onLongPress: () => _showCardDetailModal(card),
      onSecondaryTap: () => _showCardDetailModal(card),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        transform: Matrix4.diagonal3Values(
          (isSelected || isPendingTarget) ? 1.04 : 1.0,
          (isSelected || isPendingTarget) ? 1.04 : 1.0,
          1.0,
        ),
        transformAlignment: Alignment.bottomCenter,
        margin: EdgeInsets.only(
          top: (isSelected || isPendingTarget) ? 0 : 10,
          bottom: (isSelected || isPendingTarget) ? 10 : 0,
        ),
        decoration: BoxDecoration(
          color: canAfford ? const Color(0xFF1E1E24) : const Color(0xFF15151A),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: isPendingTarget
                ? Colors.cyanAccent
                : (isSelected
                    ? Colors.amberAccent
                    : (isTutorialRequired
                        ? Colors.yellowAccent
                        : (canAfford
                            ? _getAttributeColor(card.attribute)
                            : Colors.grey.shade800))),
            width: (isSelected || isPendingTarget || isTutorialRequired) ? 2.8 : 1.6,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.amberAccent.withValues(alpha: 0.65),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Stack(
          children: [
            // 카드 오리지널 2D AI 배경 일러스트 + 고대비 가독성 그라데이션 스크림
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ArtAssets.buildCardArtImage(
                      card,
                      dimOpacity: canAfford ? 0.28 : 0.65,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.82),
                            Colors.black.withValues(alpha: 0.42),
                            Colors.black.withValues(alpha: 0.94),
                          ],
                          stops: const [0.0, 0.42, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5.0, vertical: 5.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // [1] 상단 바: AP 코스트 (소모량) 배지 & 드로우/상세보기 버튼
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // AP 코스트(소모량) 배지 - 크고 명확하게 표기
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.amber
                              : (canAfford
                                  ? Colors.amber.shade900
                                  : Colors.grey.shade800),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: canAfford
                                ? Colors.amberAccent
                                : Colors.grey.shade600,
                            width: 1.1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt,
                              size: 12,
                              color: isSelected ? Colors.black : Colors.amberAccent,
                            ),
                            Text(
                              '${card.cost} AP',
                              style: TextStyle(
                                color: isSelected ? Colors.black : Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 우측 배지: 드로우 보너스 / AP 부족 + 원클릭 상세(i) 아이콘
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (card.drawBonus > 0)
                            Container(
                              margin: const EdgeInsets.only(right: 3),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.cyan.shade900,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: Colors.cyanAccent,
                                  width: 0.9,
                                ),
                              ),
                              child: Text(
                                '+${card.drawBonus}D',
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else if (!canAfford)
                            Container(
                              margin: const EdgeInsets.only(right: 3),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.shade900.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'AP부족',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (!isSelected)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _showCardDetailModal(card),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white54,
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.info_outline,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),

                  // [2] 상단 바로 아래: 현재 타겟 부위에 대한 [실시간 속성 상성 배지]
                  if (card.isAttackCard || card.isDebuffCard) ...[
                    if (attrMult == 2.0)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade600,
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.amber.withValues(alpha: 0.45),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Text(
                            '★ 약점 2.0x',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      )
                    else if (attrMult == 0.5)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red.shade900.withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.redAccent, width: 0.9),
                        ),
                        child: const Center(
                          child: Text(
                            '▼ 반감 0.5x',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Center(
                          child: Text(
                            '상성 1.0x',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ] else if (card.isDefenseCard) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade900.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: Colors.lightBlueAccent.withValues(alpha: 0.5),
                          width: 0.7,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          '🛡 파티 방어',
                          style: TextStyle(
                            color: Colors.lightBlueAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.shade900.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: Colors.greenAccent.withValues(alpha: 0.5),
                          width: 0.7,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          '💖 전체 힐',
                          style: TextStyle(
                            color: Colors.greenAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],

                  // [3] 카드 중앙: 고대비 다크 네임플레이트 + 속성 엠블럼 & 카드명 & 태그
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0D101A),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: _getAttributeColor(card.attribute)
                            .withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: _getAttributeColor(card.attribute),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            '${_getAttributeIcon(card.attribute)} ${card.attribute.label} 속성',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          card.name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            shadows: [
                              Shadow(blurRadius: 4),
                            ],
                          ),
                        ),
                        if (card.skillSpec.tags.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 2,
                            runSpacing: 2,
                            alignment: WrapAlignment.center,
                            children: card.skillSpec.tags
                                .take(2)
                                .map(
                                  (tag) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 0.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.deepPurple.shade900
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(3),
                                      border: Border.all(
                                        color: Colors.amberAccent
                                            .withValues(alpha: 0.65),
                                        width: 0.7,
                                      ),
                                    ),
                                    child: Text(
                                      tag,
                                      style: const TextStyle(
                                        color: Colors.amberAccent,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // [4] 카드 하단: 고대비 위력/효과 수치 패널
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: attrMult == 2.0
                            ? Colors.amberAccent.withValues(alpha: 0.7)
                            : Colors.white24,
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          card.isDefenseCard
                              ? '방어 +${card.value}'
                              : (card.isHealCard
                                  ? '치유 +${card.value}'
                                  : (attrMult == 2.0
                                      ? '위력 ${(card.value * 2.0).round()}'
                                      : '위력 ${card.value}')),
                          style: TextStyle(
                            color: attrMult == 2.0
                                ? Colors.amberAccent
                                : Colors.amber.shade100,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (attrMult == 2.0 &&
                            (card.isAttackCard || card.isDebuffCard))
                          const Text(
                            '약점 2배 적용',
                            style: TextStyle(
                              color: Colors.orangeAccent,
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (isTutorialRequired)
              Positioned(
                top: 2,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    key: const Key('tutorial_required_card_badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade700,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.white),
                    ),
                    child: const Text(
                      '★ 지정 카드',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            if (isPendingTarget)
              Positioned(
                top: 2,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.cyan.shade800,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.cyanAccent),
                    ),
                    child: const Text(
                      '대상 클릭!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            // 선택됨(READY) 오버레이
            if (isSelected)
              Container(
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check, color: Colors.black, size: 10),
                        SizedBox(width: 1),
                        Text(
                          'READY',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 전투 중 활성화된 파티 버프·직업 전용 기믹 버프·보스 디버프 상태창
  Widget _buildBattleStatusEffectsBar() {
    final physDef = _engine.persistentDefenseFor(BossAttackKind.physical);
    final magDef = _engine.persistentDefenseFor(BossAttackKind.magic);
    final atkBonusPct = (_engine.partyAttackBonusRate * 100).round();
    final critPct = (_engine.partyCritChance * 100).round();

    return Container(
      key: const Key('battle_status_effects_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white12),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (atkBonusPct > 0)
              _buildSummaryStatusChip(
                icon: Icons.trending_up,
                text: '공+$atkBonusPct%',
                color: Colors.orangeAccent,
              ),
            if (critPct > 10)
              _buildSummaryStatusChip(
                icon: Icons.auto_awesome,
                text: '크리 $critPct%',
                color: Colors.amberAccent,
              ),
            if (physDef > 0 || magDef > 0)
              _buildSummaryStatusChip(
                icon: Icons.shield,
                text: '물방+$physDef · 마방+$magDef',
                color: Colors.lightBlueAccent,
              ),
            ..._engine.partyBuffs.map(
              (b) => _buildStatusEffectChip(
                buff: b,
                isDebuff: false,
              ),
            ),
            ..._engine.bossDebuffs.map(
              (d) => _buildStatusEffectChip(
                buff: d,
                isDebuff: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStatusChip({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.only(right: 5),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusEffectChip({
    required ActiveBuff buff,
    required bool isDebuff,
  }) {
    final bool isJobSpecific = buff.targetJob != null;
    final Color accent;
    final IconData icon;
    if (isDebuff) {
      accent = Colors.purpleAccent;
      icon = Icons.arrow_downward;
    } else if (isJobSpecific) {
      accent = Colors.amberAccent;
      icon = Icons.bolt;
    } else if (buff.type == BuffType.defenseUp) {
      accent = Colors.cyanAccent;
      icon = Icons.security;
    } else if (buff.type == BuffType.critUp) {
      accent = Colors.yellowAccent;
      icon = Icons.star;
    } else {
      accent = Colors.greenAccent;
      icon = Icons.arrow_upward;
    }

    final tooltipText = isJobSpecific
        ? '[${buff.targetJob!.label} 전용] ${buff.label} (남은 ${buff.remainingTurns}턴)'
        : '${buff.label} (남은 ${buff.remainingTurns}턴)';

    return Tooltip(
      message: tooltipText,
      child: Container(
        margin: const EdgeInsets.only(right: 5),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: (isDebuff
                  ? Colors.deepPurple.shade900
                  : isJobSpecific
                      ? Colors.brown.shade900
                      : Colors.indigo.shade900)
              .withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: accent.withValues(alpha: 0.75)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: accent),
            const SizedBox(width: 3),
            Text(
              buff.label,
              style: TextStyle(
                color: accent,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                '${buff.remainingTurns}T',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 실전 전투 튜토리얼 전용 1~4턴 4직업별 가이드 배너 (5턴부터 자유 전투 안내)
  Widget _buildTutorialBattleGuideBanner() {
    final turn = _engine.turnNumber;
    final isGuidedTurn = turn <= 4;

    String badgeText;
    String guideMessage;

    if (!isGuidedTurn) {
      badgeText = 'TUTORIAL COMPLETE · 자유 전투';
      guideMessage =
          '4직업 튜토리얼 완료! 이제부터 AI 자동/수동 모드를 자유롭게 전환하며 원하는 전략으로 드래곤을 토벌해 보세요.';
    } else if (turn == 1) {
      badgeText = '튜토리얼 1 / 4턴 · 용병 (약점 공격)';
      guideMessage =
          '[용병] 하단 지정 공격 카드를 먼저 클릭한 뒤 상단 [훈련용 드래곤] 체력바를 클릭하고 [전투개시]를 누르세요!';
    } else if (turn == 2) {
      badgeText = '튜토리얼 2 / 4턴 · 부호 (파티 방어막)';
      guideMessage =
          '[부호] 드래곤의 전체공격에 대비해 지정 방어 카드를 먼저 클릭하고 좌측 아군(ALL)을 클릭한 뒤 [전투개시]를 누르세요!';
    } else if (turn == 3) {
      badgeText = '튜토리얼 3 / 4턴 · 도적 (디버프 & 마법)';
      guideMessage =
          '[도적] 지정 디버프 카드를 먼저 클릭하고 상단 드래곤 체력바를 클릭해 공격력을 약화시킨 뒤 [전투개시]를 누르세요!';
    } else {
      badgeText = '튜토리얼 4 / 4턴 · 가희 (전체 치유 & 체인)';
      guideMessage =
          '[가희] 지정 힐 카드를 먼저 클릭하고 좌측 [ALL]을 클릭해 파티를 회복하세요! (5턴부터 자유 전투 & AI 전환 가능)';
    }

    return Container(
      key: const Key('tutorial_battle_guide_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xF0101829),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isGuidedTurn ? Colors.amberAccent : Colors.greenAccent,
          width: 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.70),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (isGuidedTurn ? Colors.amber : Colors.green)
                      .withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color:
                        isGuidedTurn ? Colors.amberAccent : Colors.greenAccent,
                  ),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color:
                        isGuidedTurn ? Colors.amberAccent : Colors.greenAccent,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const Spacer(),
              if (isGuidedTurn)
                Row(
                  children: JobClass.values.map((job) {
                    final isCurrent = _currentControlJob == job;
                    final hasSelected =
                        _engine.party[job]!.selectedActions.isNotEmpty;
                    return GestureDetector(
                      key: Key('tutorial_job_chip_${job.name}'),
                      onTap: () {
                        unawaited(SoundService().playSfx(SfxType.click));
                        setState(() {
                          _currentControlJob = job;
                          _pendingTargetCard = null;
                        });
                      },
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? job.color.withValues(alpha: 0.85)
                              : Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: isCurrent
                                ? Colors.white
                                : (hasSelected
                                    ? Colors.greenAccent
                                    : Colors.white24),
                          ),
                        ),
                        child: Text(
                          '${job.label}${hasSelected ? ' ✔' : ''}',
                          style: TextStyle(
                            color: isCurrent ? Colors.white : Colors.white70,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                )
              else
                TextButton(
                  onPressed: () {
                    setState(() {
                      _tutorialFreePlayNoticeDismissed = true;
                    });
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 24),
                  ),
                  child: const Text(
                    '닫기',
                    style: TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  guideMessage,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              ),
              if (isGuidedTurn) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _tutorialDialogueStep = 1;
                      _showTutorialCenterOverlay = true;
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.amberAccent,
                    side: const BorderSide(color: Colors.amberAccent),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 26),
                  ),
                  child: const Text(
                    '적·미션 다시보기',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// 원작 튜토리얼(mXLgYO5gL2c) 스타일: 우아사하 내비게이터 대화 -> 적 기본 정보 + 지정 카드 안내 오버레이
  Widget _buildTutorialCenterOverlay() {
    final boss = _engine.boss;
    final turn = _engine.turnNumber;
    final focusJob = _tutorialFocusJob;
    final reqCard = _tutorialRequiredCardForTurn();
    final nextPattern = boss.getPatternForTurn(turn);

    final String turnHeadline;
    final String storyDialogue;
    final String stepFlowText;
    if (turn == 1) {
      turnHeadline = '튜토리얼 1 / 4턴 · 용병 (약점 공격 & 코스트)';
      storyDialogue =
          '아서님! 훈련장에 거대한 [훈련용 드래곤]이 나타났습니다!\n'
          '1~4턴 동안 4명의 아서를 차례로 조작해 보아요. 먼저 [용병]으로 드래곤의 약점을 찔러보세요!';
      stepFlowText =
          '① 하단 용병 손패에서 [${reqCard?.name ?? '지정 카드'}]를 먼저 클릭하세요.\n'
          '② 그 다음 상단 [${boss.body.name}] 체력바를 클릭해 공격 대상을 지정하세요!\n'
          '③ 나머지 3명의 동료는 AI가 자동 지원합니다. [전투개시]를 눌러 공격하세요!';
    } else if (turn == 2) {
      turnHeadline = '튜토리얼 2 / 4턴 · 부호 (파티 방어막 전개)';
      storyDialogue =
          '훌륭해요! 2턴에는 드래곤이 강력한 전체공격을 준비하고 있습니다.\n'
          '이번 턴은 든든한 수호자 [부호]를 조작해 파티 전체를 보호하는 방어막을 펼쳐보아요!';
      stepFlowText =
          '① 하단 부호 손패에서 [${reqCard?.name ?? '지정 방어 카드'}]를 먼저 클릭하세요.\n'
          '② 그 다음 좌측 [ALL] 버튼을 클릭해 방어막 시전을 확정하세요!\n'
          '③ 준비가 끝나면 [전투개시]를 눌러 동료들과 함께 방어 태세를 갖추세요.';
    } else if (turn == 3) {
      turnHeadline = '튜토리얼 3 / 4턴 · 도적 (보스 약화 디버프)';
      storyDialogue =
          '3턴에는 드래곤의 가장 강력한 브레스가 날아옵니다!\n'
          '방어막만으로는 부족하니 이번 턴은 [도적]으로 드래곤의 공격력을 직접 깎아보아요!';
      stepFlowText =
          '① 하단 도적 손패에서 [${reqCard?.name ?? '지정 디버프 카드'}]를 먼저 클릭하세요.\n'
          '② 그 다음 상단 [${boss.body.name}] 체력바를 클릭해 마법 타격과 약화를 적용하세요!\n'
          '③ 동료 AI와 함께 브레스를 버텨낸 뒤 [전투개시]를 누르세요.';
    } else {
      turnHeadline = '튜토리얼 4 / 4턴 · 가희 (전체 치유 & 체인)';
      storyDialogue =
          '마지막 4번째 아서, 파티의 생명줄 [가희] 차례입니다!\n'
          '동료들의 체력을 회복하고 아군과 같은 속성 체인을 이어 강력한 반격을 마무리해 보아요!';
      stepFlowText =
          '① 하단 가희 손패에서 [${reqCard?.name ?? '지정 힐 카드'}]를 먼저 클릭하세요.\n'
          '② 그 다음 좌측 아군 포트레이트를 클릭해 전체 회복을 확정하세요!\n'
          '③ 5턴부터는 AI 자동/수동 모드를 자유롭게 선택해 직접 토벌할 수 있습니다.';
    }

    final isStoryPhase = _tutorialDialogueStep == 0;

    return ColoredBox(
      key: const Key('tutorial_center_overlay'),
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: Container(
          width: 630,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF161C2C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.amberAccent, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.75),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 원작 튜토리얼 스승 스카아하 포트레이트
                  Container(
                    key: const Key('tutorial_navigator_portrait'),
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amberAccent, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.35),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        ArtAssets.tutorialScathach,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purpleAccent.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.purpleAccent),
                          ),
                          child: const Text(
                            '스승 · 스카아하',
                            style: TextStyle(
                              color: Colors.purpleAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          turnHeadline,
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (isStoryPhase) ...[
                // 1단계: 원작 우아사하 내비게이터 대화창
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amberAccent.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    storyDialogue,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      height: 1.55,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    key: const Key('tutorial_dialogue_next_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyanAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      unawaited(SoundService().playSfx(SfxType.click));
                      setState(() {
                        _tutorialDialogueStep = 1;
                      });
                    },
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text(
                      '다음 (적 정보 · 미션 확인)',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                // 2단계: 적(보스) 기본 정보 + 필수 지정 카드 미션
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '적 기본 정보 · ${boss.name}',
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        boss.isSinglePart
                            ? '• 속성: ${boss.body.attribute.label}속성 (약점: ${_getWeaknessAttribute(boss.body.attribute).label} 2.0x) · HP ${boss.body.currentHp}/${boss.body.maxHp}\n'
                                '• 이번 턴 예고: ${nextPattern.name} (${nextPattern.attackKind.label} · ${nextPattern.isAoe ? '전체공격' : '단일공격'})'
                            : '• 본체: ${boss.body.attribute.label}속성 (약점: ${_getWeaknessAttribute(boss.body.attribute).label}) · HP ${boss.body.currentHp}/${boss.body.maxHp}\n'
                                '• 무기: ${boss.weapon.attribute.label}속성 (약점: ${_getWeaknessAttribute(boss.weapon.attribute).label}) · HP ${boss.weapon.currentHp}/${boss.weapon.maxHp}\n'
                                '• 이번 턴 예고: ${nextPattern.name} (${nextPattern.attackKind.label} · ${nextPattern.isAoe ? '전체공격' : '단일공격'})',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade900.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.cyanAccent.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reqCard != null
                            ? '필수 지정 카드 (${focusJob.label}): [${reqCard.name}] (${reqCard.attribute.label} · ${reqCard.cost} AP)'
                            : '필수 미션 (${focusJob.label})',
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stepFlowText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    key: const Key('tutorial_overlay_confirm_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amberAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      unawaited(SoundService().playSfx(SfxType.click));
                      setState(() {
                        _showTutorialCenterOverlay = false;
                        _currentControlJob = focusJob;
                      });
                    },
                    icon: const Icon(Icons.touch_app, size: 18),
                    label: const Text(
                      '확인 · 지정 카드 선택하기',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 원작 스타일 대형 시네마틱 카드 스킬 컷인 연출 (상·하단 레터박스 + 스킬명 + 대형 발광 아트워크 + 대사 자막)
  Widget _buildOriginalCinematicCutIn(CardActionResult action) {
    final card = action.card;
    final attrColor = _getAttributeColor(card.attribute);
    final skillTitle =
        (card.skillName != null && card.skillName!.trim().isNotEmpty)
            ? card.skillName!
            : card.name;
    final String quoteText;
    if (card.isHealCard) {
      quoteText = '기운 내! 모두의 상처를 치유할게! (+${action.effectiveValue} HP)';
    } else if (card.isDefenseCard) {
      quoteText = '내가 모두를 지켜내겠어! (+${action.effectiveValue} DEF)';
    } else if (card.isDebuffCard) {
      quoteText = '빈틈을 노려 약화시킨다! (${action.effectiveValue} 피해)';
    } else {
      quoteText = action.isCritical
          ? '전력을 다한 회심의 일격! (${action.effectiveValue} CRIT!)'
          : '받아라! ${card.name}! (${action.effectiveValue} 피해)';
    }

    return Stack(
      key: const Key('cinematic_skill_cutin'),
      fit: StackFit.expand,
      children: [
        // 배경 방사형 시네마틱 빛줄기 오버레이
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.28, 0.0),
              radius: 0.95,
              colors: [
                attrColor.withValues(alpha: 0.42),
                Colors.lightBlueAccent.withValues(alpha: 0.16),
                Colors.black.withValues(alpha: 0.58),
              ],
            ),
          ),
        ),

        // 중앙~우측 대형 발광 링 + 카드 아트워크 확대 연출
        Positioned(
          right: 110,
          top: 96,
          bottom: 72,
          child: Center(
            child: Container(
              width: 310,
              height: 310,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.88),
                    attrColor.withValues(alpha: 0.65),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.62, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: attrColor.withValues(alpha: 0.72),
                    blurRadius: 42,
                    spreadRadius: 12,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 236,
                  height: 236,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.55),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: ArtAssets.buildCardArtImage(card),
                  ),
                ),
              ),
            ),
          ),
        ),

        // 상단 시네마틱 레터박스 + 대형 스킬명 & 부제
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 98,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.94),
                  Colors.black.withValues(alpha: 0.78),
                  Colors.transparent,
                ],
              ),
            ),
            padding: const EdgeInsets.only(left: 140, top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  skillTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                    shadows: [
                      Shadow(blurRadius: 10),
                      Shadow(color: Colors.cyanAccent, blurRadius: 14),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${card.name}  ·  ${action.job.label} (${card.attribute.label}속성)',
                  style: TextStyle(
                    color: Colors.amber.shade200,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    shadows: const [Shadow(blurRadius: 6)],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 하단 시네마틱 레터박스 + 원작 스타일 대사 자막
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 66,
          child: Container(
            color: Colors.black.withValues(alpha: 0.88),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              quoteText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                shadows: [Shadow(blurRadius: 6)],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 원작 스타일 좌측 아군 전체(ALL) 청색 발광 타겟 버튼
  Widget _buildAllyAllTargetOverlay() {
    return GestureDetector(
      key: const Key('ally_all_target_btn'),
      onTap: _commitAllAllyTarget,
      child: Container(
        width: 186,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.cyanAccent.withValues(alpha: 0.28),
              Colors.lightBlueAccent.withValues(alpha: 0.62),
              Colors.cyanAccent.withValues(alpha: 0.28),
            ],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.cyanAccent, width: 2.2),
          boxShadow: [
            BoxShadow(
              color: Colors.cyanAccent.withValues(alpha: 0.65),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '선택 ALL',
              style: TextStyle(
                color: Color(0xFF061626),
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.5,
                shadows: [
                  Shadow(color: Colors.cyanAccent, blurRadius: 10),
                  Shadow(color: Colors.white, blurRadius: 4),
                ],
              ),
            ),
            SizedBox(height: 2),
            Text(
              '아군 전체 적용 (클릭)',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(blurRadius: 4)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 원작 스타일 중앙 적 전체(ALL) 황금 원형 발광 타겟 레티클
  Widget _buildEnemyAllTargetOverlay() {
    return GestureDetector(
      key: const Key('enemy_all_target_btn'),
      onTap: _commitAllEnemyTarget,
      child: Container(
        width: 124,
        height: 124,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            colors: [
              Color(0xFFFFF9C4),
              Color(0xFFFFD54F),
              Color(0xFFFF8F00),
            ],
            stops: [0.0, 0.55, 1.0],
          ),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.amberAccent.withValues(alpha: 0.85),
              blurRadius: 26,
              spreadRadius: 6,
            ),
            BoxShadow(
              color: Colors.deepOrangeAccent.withValues(alpha: 0.55),
              blurRadius: 36,
              spreadRadius: 10,
            ),
          ],
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'ALL',
              style: TextStyle(
                color: Color(0xFF4E2600),
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.0,
                shadows: [
                  Shadow(color: Colors.white, blurRadius: 6),
                ],
              ),
            ),
            Text(
              '적 전체 공격',
              style: TextStyle(
                color: Color(0xFF3E1D00),
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
