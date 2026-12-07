import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/art_assets.dart';
import '../models/boss_model.dart';
import '../models/card_model.dart';
import '../services/game_save_service.dart';
import '../services/sound_service.dart';
import '../widgets/card_detail_dialog.dart';
import '../widgets/cathedral_hall_backdrop.dart';
import '../widgets/game_menu_button.dart';
import 'battle_screen.dart';

class RaidDeckScreen extends StatefulWidget {
  /// 로비에서 넘어온 덱 상태 (없으면 기본값으로 초기화)
  final Map<JobClass, List<CardModel>>? initialDecks;

  /// 레이드 진입 / 편집 시 최초 선택될 직업 (기본 용병)
  final JobClass initialJob;

  /// 로비의 덱 편집 메뉴에서 진입했는지 여부 (true일 경우 '레이드 시작' 대신 '돌아가기' 제공)
  final bool isFromLobby;

  /// 도전할 레이드 보스 ID
  final BossId bossId;

  const RaidDeckScreen({
    super.key,
    this.initialDecks,
    this.initialJob = JobClass.mercenary,
    this.isFromLobby = false,
    this.bossId = BossId.oltrite,
  });

  @override
  State<RaidDeckScreen> createState() => _RaidDeckScreenState();
}

class _RaidDeckScreenState extends State<RaidDeckScreen> {
  late JobClass _currentJob;
  late JobClass _mainPlayerJob;

  // 직업별 30장 카드의 전체 풀
  final Map<JobClass, List<CardModel>> _cardPools = {};

  // 직업별 현재 장착 중인 10장 덱 카드 리스트 (순서 보장: 0번 index가 Leader)
  final Map<JobClass, List<CardModel>> _equippedDecks = {};

  // 보호(잠금) 설정된 카드 ID 집합
  final Set<String> _protectedCardIds = {};

  void _openCardDetail(CardModel card, {bool isLeader = false}) {
    showCardDetailDialog(
      context,
      card: card,
      isLeader: isLeader,
      initialProtected: _protectedCardIds.contains(card.id),
      onProtectedChanged: (protected) {
        setState(() {
          if (protected) {
            _protectedCardIds.add(card.id);
          } else {
            _protectedCardIds.remove(card.id);
          }
        });
        GameSaveService().setCardProtected(card.id, protected);
      },
    );
  }

  BossModel get _targetBoss => BossModel.createById(widget.bossId);

  @override
  void initState() {
    super.initState();
    _currentJob = widget.initialJob;
    _mainPlayerJob = widget.initialJob;
    final saveService = GameSaveService();
    _protectedCardIds.addAll(saveService.protectedCardIds);
    final preferredAttrs = _targetBoss.recommendedWeaknessAttributes;
    // 카드 풀 초기화 (전달받은 덱 -> 저장된 덱 -> 선택 보스 약점 기반 추천 덱 순으로 복원)
    for (final job in JobClass.values) {
      final pool = CardModel.getCardPoolByJob(job);
      _cardPools[job] = pool;
      final deck = List<CardModel>.from(
        widget.initialDecks?[job] ??
            saveService.getSavedDeck(job) ??
            CardModel.buildRecommendedDeck(
              pool,
              preferredAttributes: preferredAttrs,
            ),
      );
      _sortSubDeckByRarity(deck);
      _equippedDecks[job] = deck;
    }
  }

  /// 리더(0번)를 제외한 서브 카드(1번~)를 레어도 낮은 순(SR -> UR -> MR)으로 정렬
  void _sortSubDeckByRarity(List<CardModel> deck) {
    if (deck.length <= 2) return;
    final sub = deck.sublist(1)
      ..sort((a, b) {
        final rarityCmp = a.rarityOrder.compareTo(b.rarityOrder);
        if (rarityCmp != 0) return rarityCmp;
        final costCmp = a.cost.compareTo(b.cost);
        if (costCmp != 0) return costCmp;
        return a.name.compareTo(b.name);
      });
    deck.replaceRange(1, deck.length, sub);
  }

  // 현재 직업 덱의 편성 코스트 합산
  int _currentDeckCost(JobClass job) {
    return (_equippedDecks[job] ?? []).fold(0, (sum, c) => sum + c.deckCost);
  }

  // 편성 코스트 초과 여부
  bool _isDeckCostOver(JobClass job) {
    return _currentDeckCost(job) > CardModel.maxDeckCost;
  }

  // 자동 추천 덱 전략 (신규 직업·빌드업 vs 기존 약점·화력 우선)
  RecommendedDeckStrategy _recommendedStrategy =
      RecommendedDeckStrategy.balancedBuildup;

  // 자동 추천 덱 (선택 보스 약점 속성 + 선택 전략 기반, 코스트 50 CP 이하)
  void _autoFillDeck(JobClass job) {
    SoundService().playSfx(SfxType.click);
    final recommended = CardModel.buildRecommendedDeck(
      _cardPools[job]!,
      preferredAttributes: _targetBoss.recommendedWeaknessAttributes,
      targetJob: job,
      strategy: _recommendedStrategy,
    );
    _sortSubDeckByRarity(recommended);
    setState(() {
      _equippedDecks[job] = recommended;
    });
    GameSaveService().saveDeck(job, recommended);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${job.label} [${_recommendedStrategy.label}] 추천 덱 편성 완료!',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // 4직업 전원 선택 보스 약점 속성 + 선택 전략 기반 추천 덱 일괄 편성
  void _autoFillAllDecks() {
    SoundService().playSfx(SfxType.click);
    final preferredAttrs = _targetBoss.recommendedWeaknessAttributes;
    setState(() {
      for (final job in JobClass.values) {
        final rec = CardModel.buildRecommendedDeck(
          _cardPools[job]!,
          preferredAttributes: preferredAttrs,
          targetJob: job,
          strategy: _recommendedStrategy,
        );
        _sortSubDeckByRarity(rec);
        _equippedDecks[job] = rec;
      }
    });
    GameSaveService().saveAllDecks(_equippedDecks);
    final attrLabels = preferredAttrs.map((a) => a.label).join(' · ');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${_targetBoss.name} 약점($attrLabels) · [${_recommendedStrategy.label}] 4인 추천 덱 편성 완료!',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // 카드 교체/선택/해제 및 일괄 편성 모달 팝업
  void _showCardSwapModal(int slotIndex, {bool isBatchMode = false}) {
    final pool = _cardPools[_currentJob]!;
    final currentDeck = _equippedDecks[_currentJob]!;
    final ScrollController modalScrollController = ScrollController();
    CardAttribute? selectedFilter; // 속성 필터
    String? selectedRarityFilter; // 등급 필터
    String? selectedEffectFilter; // 효과(역할) 필터: 공격(딜), 디버프, 버프, 힐
    String sortMode =
        'rarity'; // 정렬방식: 'rarity'(레어도순), 'cost_asc'(코스트 ↑), 'cost_desc'(코스트 ↓)

    String sortModeLabel(String mode) {
      switch (mode) {
        case 'cost_asc':
          return '코스트 낮은순';
        case 'cost_desc':
          return '코스트 높은순';
        default:
          return '레어도순';
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.94,
      ),
      backgroundColor: const Color(0xFF15120E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final currentCost = currentDeck.fold(
              0,
              (sum, c) => sum + c.deckCost,
            );
            final isDeckFull = currentDeck.length >= 10;
            final isCostOver = currentCost > CardModel.maxDeckCost;

            // 속성, 등급, 효과(딜/디버프/버프/힐)로 필터링 후 선택된 정렬방식 적용
            final filteredCards =
                pool.where((c) {
                  if (selectedFilter != null && c.attribute != selectedFilter) {
                    return false;
                  }
                  if (selectedRarityFilter != null &&
                      c.rarity != selectedRarityFilter) {
                    return false;
                  }
                  if (selectedEffectFilter != null) {
                    final spec = c.skillSpec;
                    switch (selectedEffectFilter) {
                      case '공격(딜)':
                        if (!c.isAttackCard) return false;
                        break;
                      case '디버프':
                        if (!c.isDebuffCard && spec.defenseDownRate <= 0) {
                          return false;
                        }
                        break;
                      case '버프':
                        if (!c.isDefenseCard &&
                            spec.attackBuffPercent <= 0 &&
                            spec.critChanceBonus <= 0) {
                          return false;
                        }
                        break;
                      case '힐':
                        if (!c.isHealCard) return false;
                        break;
                    }
                  }
                  return true;
                }).toList()..sort((a, b) {
                  if (sortMode == 'cost_asc') {
                    final costCmp = a.cost.compareTo(b.cost);
                    if (costCmp != 0) return costCmp;
                    final rarityCmp = a.rarityOrder.compareTo(b.rarityOrder);
                    if (rarityCmp != 0) return rarityCmp;
                    return a.name.compareTo(b.name);
                  }
                  if (sortMode == 'cost_desc') {
                    final costCmp = b.cost.compareTo(a.cost);
                    if (costCmp != 0) return costCmp;
                    final rarityCmp = b.rarityOrder.compareTo(a.rarityOrder);
                    if (rarityCmp != 0) return rarityCmp;
                    return a.name.compareTo(b.name);
                  }
                  final rarityCmp = a.rarityOrder.compareTo(b.rarityOrder);
                  if (rarityCmp != 0) return rarityCmp;
                  final costCmp = a.cost.compareTo(b.cost);
                  if (costCmp != 0) return costCmp;
                  return a.name.compareTo(b.name);
                });

            return Container(
              height: MediaQuery.of(context).size.height * 0.90,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1F1B16), Color(0xFF12100C)],
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              ),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── [1] 원작 상단 HUD 바 (정렬방식 · 기사/소재/창고 탭 · 소지 수 · 닫기) ──
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF3A352D), Color(0xFF1C1915)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFB59656),
                        width: 1.4,
                      ),
                    ),
                    child: Row(
                      children: [
                        // 원작 [정렬방식] 버튼
                        InkWell(
                          key: const Key('modal_sort_cycle_button'),
                          onTap: () {
                            SoundService().playSfx(SfxType.click);
                            setModalState(() {
                              sortMode = sortMode == 'rarity'
                                  ? 'cost_asc'
                                  : (sortMode == 'cost_asc'
                                        ? 'cost_desc'
                                        : 'rarity');
                            });
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF4F4638), Color(0xFF2B251D)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFFD8B872),
                                width: 1.1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '정렬방식',
                                  style: TextStyle(
                                    color: Color(0xFFF3DCA0),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  sortModeLabel(sortMode),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // 원작 상단 탭 (기사 활성 / 소재 · 창고 비활성)
                        _buildOriginalModalTab('기사', isActive: true),
                        const SizedBox(width: 6),
                        _buildOriginalModalTab('소재', isActive: false),
                        const SizedBox(width: 6),
                        _buildOriginalModalTab('창고', isActive: false),
                        const Spacer(),
                        Text(
                          '소지 수  ${filteredCards.length} / ${pool.length}장',
                          style: const TextStyle(
                            color: Color(0xFFEBD9B0),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  // ── [2] 서브 안내 & 실시간 덱 현황 바 ──
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141824),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isDeckFull && !isCostOver)
                            ? Colors.greenAccent.withValues(alpha: 0.65)
                            : const Color(0xFF9F844F).withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          isBatchMode
                              ? '덱 카드 일괄 편성 (${_currentJob.label})'
                              : (slotIndex == 0
                                    ? 'LEADER 덱 카드 교체 (필수 1장)'
                                    : '덱 카드 교체 · 교체할 기사 카드를 선택해 주세요 (#${slotIndex + 1})'),
                          style: const TextStyle(
                            color: Color(0xFFFFEAB8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          '장착: ${currentDeck.length} / 10장',
                          style: TextStyle(
                            color: isDeckFull
                                ? Colors.greenAccent
                                : Colors.amber,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'CP: $currentCost / ${CardModel.maxDeckCost}',
                          style: TextStyle(
                            color: isCostOver
                                ? Colors.redAccent
                                : Colors.cyanAccent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        if (currentDeck.length > 1)
                          OutlinedButton.icon(
                            key: const Key('modal_clear_sub_cards_button'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent.shade100,
                              side: BorderSide(
                                color: Colors.redAccent.withValues(alpha: 0.7),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(60, 26),
                            ),
                            onPressed: () {
                              setState(() {
                                currentDeck.removeRange(1, currentDeck.length);
                              });
                              SoundService().playSfx(SfxType.click);
                              GameSaveService().saveDeck(
                                _currentJob,
                                currentDeck,
                              );
                              setModalState(() {});
                            },
                            icon: const Icon(Icons.delete_sweep, size: 14),
                            label: const Text(
                              '리더 외 해제',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // 속성 필터 칩 바
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text(
                          '속성 필터: ',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        ChoiceChip(
                          label: const Text('전체'),
                          selected: selectedFilter == null,
                          onSelected: (val) {
                            setModalState(() => selectedFilter = null);
                          },
                          backgroundColor: const Color(0xFF2B2F3C),
                          selectedColor: Colors.amber,
                          side: BorderSide(
                            color: selectedFilter == null
                                ? Colors.amberAccent
                                : Colors.white24,
                          ),
                          labelStyle: TextStyle(
                            color: selectedFilter == null
                                ? Colors.black
                                : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ...CardAttribute.values.map((attr) {
                          final isSelected = selectedFilter == attr;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(attr.label),
                              selected: isSelected,
                              onSelected: (val) {
                                setModalState(
                                  () => selectedFilter = val ? attr : null,
                                );
                              },
                              backgroundColor: const Color(0xFF2B2F3C),
                              selectedColor: _getAttributeColor(attr),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white24,
                              ),
                              labelStyle: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 등급(레어도) 필터 칩 바 (낮은 등급 순: SR -> UR -> MR)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text(
                          '등급 필터: ',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        ChoiceChip(
                          label: const Text('전체 등급'),
                          selected: selectedRarityFilter == null,
                          onSelected: (val) {
                            setModalState(() => selectedRarityFilter = null);
                          },
                          backgroundColor: const Color(0xFF2B2F3C),
                          selectedColor: Colors.tealAccent.shade700,
                          side: BorderSide(
                            color: selectedRarityFilter == null
                                ? Colors.tealAccent
                                : Colors.white24,
                          ),
                          labelStyle: TextStyle(
                            color: selectedRarityFilter == null
                                ? Colors.black
                                : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ...const ['SR', 'UR', 'MR'].map((rarity) {
                          final isSelected = selectedRarityFilter == rarity;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(rarity),
                              selected: isSelected,
                              onSelected: (val) {
                                setModalState(
                                  () => selectedRarityFilter = val
                                      ? rarity
                                      : null,
                                );
                              },
                              backgroundColor: const Color(0xFF2B2F3C),
                              selectedColor: _getRarityChipColor(rarity),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white24,
                              ),
                              labelStyle: TextStyle(
                                color:
                                    isSelected &&
                                        (rarity == 'UR' || rarity == 'MR')
                                    ? Colors.amberAccent
                                    : Colors.white,
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                          );
                        }),
                        const SizedBox(width: 8),
                        Text(
                          '(${filteredCards.length}장)',
                          style: TextStyle(
                            color: Colors.amber.shade200,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 효과(역할) 필터 칩 바 (공격/디버프/버프/힐)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text(
                          '효과 필터: ',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        ChoiceChip(
                          label: const Text('전체 효과'),
                          selected: selectedEffectFilter == null,
                          onSelected: (_) {
                            setModalState(() => selectedEffectFilter = null);
                          },
                          backgroundColor: const Color(0xFF2B2F3C),
                          selectedColor: Colors.amber,
                          side: BorderSide(
                            color: selectedEffectFilter == null
                                ? Colors.amberAccent
                                : Colors.white24,
                          ),
                          labelStyle: TextStyle(
                            color: selectedEffectFilter == null
                                ? Colors.black
                                : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ...const [
                          ('공격(딜)', Color(0xFFC62828)),
                          ('디버프', Color(0xFF6A1B9A)),
                          ('버프', Color(0xFF1565C0)),
                          ('힐', Color(0xFF2E7D32)),
                        ].map((entry) {
                          final label = entry.$1;
                          final color = entry.$2;
                          final isSelected = selectedEffectFilter == label;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: isSelected,
                              onSelected: (val) {
                                setModalState(
                                  () =>
                                      selectedEffectFilter = val ? label : null,
                                );
                              },
                              backgroundColor: const Color(0xFF2B2F3C),
                              selectedColor: color,
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white24,
                              ),
                              labelStyle: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                          );
                        }),
                        const SizedBox(width: 10),
                        const Text(
                          '코스트 정렬: ',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        ...[
                          ('rarity', '레어도순'),
                          ('cost_asc', '코스트 ↑'),
                          ('cost_desc', '코스트 ↓'),
                        ].map((entry) {
                          final (modeKey, label) = entry;
                          final isSelected = sortMode == modeKey;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: isSelected,
                              onSelected: (_) {
                                SoundService().playSfx(SfxType.click);
                                setModalState(() => sortMode = modeKey);
                              },
                              backgroundColor: const Color(0xFF2B2F3C),
                              selectedColor: const Color(0xFFB57C1E),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.amberAccent
                                    : Colors.white24,
                              ),
                              labelStyle: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // ── [3] 원작 5열 메달 그리드 + 우측 대형 원형 [결정] / [돌아가기] ──
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 좌측~중앙: 골드 "기사" 헤더 + 5열 원형 메달 카드 그리드
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.32),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF6B5836),
                                width: 1.2,
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 원작 골드 장식 "기사" 구분 헤더
                                Container(
                                  width: 170,
                                  padding: const EdgeInsets.only(bottom: 3),
                                  margin: const EdgeInsets.only(bottom: 6),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: Color(0xFFD4AF5A),
                                        width: 1.8,
                                      ),
                                    ),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome,
                                        color: Color(0xFFE9C97B),
                                        size: 14,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        '기사',
                                        style: TextStyle(
                                          color: Color(0xFFF6E3B4),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: filteredCards.isEmpty
                                      ? const Center(
                                          child: Text(
                                            '선택한 필터 조건에 해당하는 카드가 없습니다.',
                                            style: TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                          ),
                                        )
                                      : ScrollConfiguration(
                                          behavior:
                                              const MaterialScrollBehavior()
                                                  .copyWith(
                                                    dragDevices: {
                                                      PointerDeviceKind.touch,
                                                      PointerDeviceKind.mouse,
                                                      PointerDeviceKind
                                                          .trackpad,
                                                    },
                                                  ),
                                          child: Scrollbar(
                                            controller: modalScrollController,
                                            thumbVisibility: true,
                                            radius: const Radius.circular(4),
                                            child: GridView.builder(
                                              key: const Key(
                                                'medallion_card_grid',
                                              ),
                                              controller: modalScrollController,
                                              padding: const EdgeInsets.only(
                                                right: 10,
                                                bottom: 6,
                                              ),
                                              gridDelegate:
                                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                                    crossAxisCount: 5,
                                                    mainAxisSpacing: 8,
                                                    crossAxisSpacing: 8,
                                                    childAspectRatio: 0.78,
                                                  ),
                                              itemCount: filteredCards.length,
                                              itemBuilder: (context, index) {
                                                final card =
                                                    filteredCards[index];
                                                final isEquipped = currentDeck
                                                    .any(
                                                      (c) => c.id == card.id,
                                                    );
                                                final equippedIndex =
                                                    currentDeck.indexWhere(
                                                      (c) => c.id == card.id,
                                                    );
                                                final isCurrentSlotCard =
                                                    !isBatchMode &&
                                                    slotIndex <
                                                        currentDeck.length &&
                                                    currentDeck[slotIndex].id ==
                                                        card.id;
                                                final isAddMode =
                                                    isBatchMode ||
                                                    slotIndex >=
                                                        currentDeck.length;
                                                final isFullForNewCard =
                                                    !isEquipped &&
                                                    isAddMode &&
                                                    currentDeck.length >= 10;

                                                var wouldExceedCost = false;
                                                if (!isEquipped &&
                                                    !isFullForNewCard) {
                                                  final deckCostNow =
                                                      currentDeck.fold(
                                                        0,
                                                        (sum, c) =>
                                                            sum + c.deckCost,
                                                      );
                                                  final removedCost =
                                                      (!isAddMode &&
                                                          slotIndex <
                                                              currentDeck
                                                                  .length)
                                                      ? currentDeck[slotIndex]
                                                            .deckCost
                                                      : 0;
                                                  final newCost =
                                                      deckCostNow -
                                                      removedCost +
                                                      card.deckCost;
                                                  wouldExceedCost =
                                                      newCost >
                                                      CardModel.maxDeckCost;
                                                }

                                                void handleToggleCard() {
                                                  if (isEquipped) {
                                                    if (equippedIndex == 0 &&
                                                        currentDeck.length ==
                                                            1) {
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            '리더 카드는 최소 1장 유지되어야 합니다. 교체해 주세요.',
                                                          ),
                                                          duration: Duration(
                                                            seconds: 1,
                                                          ),
                                                        ),
                                                      );
                                                      return;
                                                    }
                                                    setState(() {
                                                      currentDeck.removeWhere(
                                                        (c) => c.id == card.id,
                                                      );
                                                    });
                                                    SoundService().playSfx(
                                                      SfxType.click,
                                                    );
                                                    GameSaveService().saveDeck(
                                                      _currentJob,
                                                      currentDeck,
                                                    );
                                                    setModalState(() {});
                                                    return;
                                                  }

                                                  if (isFullForNewCard) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          '덱이 10장으로 가득 찼습니다. 먼저 다른 카드를 해제해 주세요.',
                                                        ),
                                                        duration: Duration(
                                                          seconds: 2,
                                                        ),
                                                      ),
                                                    );
                                                    return;
                                                  }

                                                  if (wouldExceedCost) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: const Text(
                                                          '편성 코스트 초과! 최대 ${CardModel.maxDeckCost} CP를 넘을 수 없습니다.\n(MR은 8 CP, UR은 5 CP, SR은 2 CP)',
                                                        ),
                                                        backgroundColor:
                                                            Colors.red.shade800,
                                                        duration:
                                                            const Duration(
                                                              seconds: 2,
                                                            ),
                                                      ),
                                                    );
                                                    return;
                                                  }

                                                  setState(() {
                                                    if (!isAddMode &&
                                                        slotIndex <
                                                            currentDeck
                                                                .length) {
                                                      currentDeck[slotIndex] =
                                                          card;
                                                    } else if (currentDeck
                                                            .length <
                                                        10) {
                                                      currentDeck.add(card);
                                                    }
                                                    _sortSubDeckByRarity(
                                                      currentDeck,
                                                    );
                                                  });
                                                  SoundService().playSfx(
                                                    SfxType.click,
                                                  );
                                                  GameSaveService().saveDeck(
                                                    _currentJob,
                                                    currentDeck,
                                                  );
                                                  setModalState(() {});
                                                }

                                                return _buildMedallionCardTile(
                                                  card: card,
                                                  isEquipped: isEquipped,
                                                  isLeader: equippedIndex == 0,
                                                  isCurrentSlotCard:
                                                      isCurrentSlotCard,
                                                  isProtected: _protectedCardIds
                                                      .contains(card.id),
                                                  isFullForNewCard:
                                                      isFullForNewCard,
                                                  wouldExceedCost:
                                                      wouldExceedCost,
                                                  isAddMode: isAddMode,
                                                  onTap: handleToggleCard,
                                                  onInspect: () =>
                                                      _openCardDetail(card),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // 우측 사이드 액션 컬럼: 원작 대형 원형 [✔ 결정] + 하단 [↩ 돌아가기]
                        SizedBox(
                          width: 112,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: GestureDetector(
                                  key: const Key('modal_batch_done_button'),
                                  onTap: () {
                                    SoundService().playSfx(SfxType.click);
                                    Navigator.pop(context);
                                  },
                                  child: Container(
                                    width: 96,
                                    height: 96,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: const RadialGradient(
                                        center: Alignment(-0.2, -0.35),
                                        radius: 0.9,
                                        colors: [
                                          Color(0xFFFF8C42),
                                          Color(0xFFE03E1A),
                                          Color(0xFF8C1408),
                                        ],
                                      ),
                                      border: Border.all(
                                        color: const Color(0xFFFFDFB0),
                                        width: 3.0,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
                                          blurRadius: 12,
                                          offset: const Offset(0, 5),
                                        ),
                                      ],
                                    ),
                                    child: const Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.check_rounded,
                                          color: Colors.white,
                                          size: 34,
                                        ),
                                        Text(
                                          '결정',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black87,
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const Text(
                                '우클릭 / 길게 누르기\n카드 상세 정보',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10.5,
                                  height: 1.35,
                                ),
                              ),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1F384D),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      side: const BorderSide(
                                        color: Color(0xFF7CA7C8),
                                        width: 1.4,
                                      ),
                                    ),
                                  ),
                                  onPressed: () {
                                    SoundService().playSfx(SfxType.click);
                                    Navigator.pop(context);
                                  },
                                  icon: const Icon(Icons.undo, size: 15),
                                  label: const Text(
                                    '돌아가기',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// 원작 상단 탭 (기사 / 소재 / 창고)
  Widget _buildOriginalModalTab(String label, {required bool isActive}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        gradient: isActive
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF5A4A30), Color(0xFF282014)],
              )
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF3A3A3A), Color(0xFF222222)],
              ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isActive ? const Color(0xFFE0C070) : Colors.white24,
          width: isActive ? 1.3 : 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isActive ? const Color(0xFFFFF0C4) : Colors.white38,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// 원작 5열 원형 메달 카드 타일 (속성 엠블럼 · 선택중/리더 · 자물쇠 · 별 · AP · 장착/해제)
  Widget _buildMedallionCardTile({
    required CardModel card,
    required bool isEquipped,
    required bool isLeader,
    required bool isCurrentSlotCard,
    required bool isProtected,
    required bool isFullForNewCard,
    required bool wouldExceedCost,
    required bool isAddMode,
    required VoidCallback onTap,
    required VoidCallback onInspect,
  }) {
    final starCount = card.rarity == 'MR' ? 6 : (card.rarity == 'UR' ? 5 : 4);
    final ringColors = card.rarity == 'MR'
        ? const [
            Color(0xFFFFE57F),
            Color(0xFFFF80AB),
            Color(0xFF80D8FF),
            Color(0xFFFFD740),
          ]
        : (card.rarity == 'UR'
              ? const [Color(0xFFFFF176), Color(0xFFFFB300), Color(0xFFFFE082)]
              : const [
                  Color(0xFFE1BEE7),
                  Color(0xFF9C27B0),
                  Color(0xFFCE93D8),
                ]);

    final actionLabel = isEquipped
        ? '해제'
        : (isFullForNewCard
              ? '10장가득'
              : (wouldExceedCost ? 'CP초과' : (isAddMode ? '장착' : '교체')));

    return GestureDetector(
      onTap: onTap,
      onLongPress: onInspect,
      onSecondaryTap: onInspect,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: isCurrentSlotCard
              ? Colors.amber.withValues(alpha: 0.16)
              : (isEquipped
                    ? const Color(0xFF2B2418).withValues(alpha: 0.72)
                    : Colors.white.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isLeader
                ? Colors.orangeAccent
                : (isEquipped
                      ? Colors.amberAccent.withValues(alpha: 0.8)
                      : Colors.white12),
            width: isEquipped ? 1.4 : 0.8,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 원형 메달 + 좌상단 속성 + 우상단 선택중/리더 + 우하단 자물쇠/AP
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest.shortestSide.clamp(
                    56.0,
                    94.0,
                  );
                  return Center(
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // 메달 외곽 테두리 + 원형 카드 아이콘
                          Positioned.fill(
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: SweepGradient(colors: ringColors),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    blurRadius: 6,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: ArtAssets.buildCardArtImage(card),
                              ),
                            ),
                          ),
                          // 좌상단 속성 원형 엠블럼
                          Positioned(
                            top: -2,
                            left: -2,
                            child: Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _getAttributeColor(card.attribute),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.4,
                                ),
                              ),
                              child: Text(
                                card.attribute.label.substring(0, 1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          // 좌하단 사용 코스트(AP) 미니 배지
                          Positioned(
                            bottom: -2,
                            left: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E1B33),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.cyanAccent),
                              ),
                              child: Text(
                                'AP ${card.cost}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          // 우상단 [리더] 또는 [선택중] 원작 알약 배지
                          if (isEquipped)
                            Positioned(
                              top: -3,
                              right: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isLeader
                                      ? const Color(0xFFFF8F00)
                                      : const Color(0xFFFFEB3B),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFF3E2723),
                                    width: 1.1,
                                  ),
                                ),
                                child: Text(
                                  isLeader ? '리더' : '선택중',
                                  style: const TextStyle(
                                    color: Color(0xFF21140B),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          // 우하단 보호 자물쇠 아이콘
                          if (isProtected)
                            Positioned(
                              bottom: -2,
                              right: -2,
                              child: Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF3B2809),
                                  border: Border.all(color: Colors.amberAccent),
                                ),
                                child: const Icon(
                                  Icons.lock,
                                  color: Colors.amberAccent,
                                  size: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 3),
            // 황금 별 줄 (MR 6성 / UR 5성 / SR 4성)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                starCount,
                (_) => const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFFFD54F),
                  size: 11.5,
                ),
              ),
            ),
            // 카드 이름
            Text(
              card.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isEquipped ? Colors.amberAccent : Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            // 하단 CP + 원클릭 액션 배지
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'CP${card.deckCost}',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: isEquipped
                        ? Colors.redAccent.shade700
                        : ((wouldExceedCost || isFullForNewCard)
                              ? Colors.grey.shade800
                              : Colors.indigo),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    actionLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // 4개 직업 덱이 모두 10장 완성되었는지 검증
  bool _isAllDecksReady() {
    return _equippedDecks.values.every(
      (deck) =>
          deck.length == 10 &&
          deck.fold(0, (sum, c) => sum + c.deckCost) <= CardModel.maxDeckCost,
    );
  }

  // 스탯 합산 연산 함수
  int _calculateStat(JobClass job, String statType) {
    final deck = _equippedDecks[job] ?? [];
    int total = 0;

    for (final card in deck) {
      if (statType == 'HP') {
        total += (card.value * 5);
      }
      if (statType == 'PHYSICAL' && job == JobClass.mercenary) {
        total += card.value;
      }
      if (statType == 'MAGIC' &&
          (job == JobClass.thief || job == JobClass.wealthy)) {
        total += card.value;
      }
      if (statType == 'HEAL' && job == JobClass.bard) {
        total += card.value;
      }
    }
    return total;
  }

  Color _getAttributeColor(CardAttribute attribute) {
    switch (attribute) {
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

  Color _getRarityChipColor(String rarity) {
    switch (rarity) {
      case 'MR':
        return Colors.pink.shade800;
      case 'UR':
        return Colors.amber.shade900;
      case 'SR':
        return Colors.purple.shade900;
      case 'R':
        return Colors.blue.shade900;
      case '☆2':
        return Colors.blueGrey.shade800;
      default:
        return Colors.grey.shade800;
    }
  }

  @override
  Widget build(BuildContext context) {
    final equipped = _equippedDecks[_currentJob]!;
    final leaderCard = equipped.isNotEmpty ? equipped[0] : null;

    return Scaffold(
      backgroundColor: const Color(0xFF171512),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: CathedralHallBackdrop()),
            Column(
              children: [
                // 상단 원작 스타일 덱 선택 HUD 바
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF2D313D), Color(0xFF171A22)],
                    ),
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.amber.shade600,
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => Navigator.pop(context, _equippedDecks),
                      ),
                      Text(
                        widget.isFromLobby ? '덱 편집' : '덱 편성',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(blurRadius: 4)],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        '편성할 아서와 교체할 기사 카드를 선택해 주세요',
                        style: TextStyle(
                          color: Colors.amber.shade200,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      const GameMenuButton(
                        compact: true,
                        screenGuide:
                            '카드를 탭해 교체하고, 카드를 길게 클릭(또는 우클릭)해 세부정보를 확인할 수 있습니다.',
                      ),
                    ],
                  ),
                ),

                // 상단 직업 선택 탭
                Container(
                  color: Colors.black.withValues(alpha: 0.65),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  child: Row(
                    children: JobClass.values.map((job) {
                      final isSelected = _currentJob == job;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSelected
                                  ? job.color
                                  : const Color(0xFF2B2E38),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                  color: isSelected
                                      ? Colors.amber
                                      : Colors.white24,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                            ),
                            onPressed: () => setState(() {
                              _currentJob = job;
                              _mainPlayerJob = job;
                            }),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${job.label} 덱',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                if (!widget.isFromLobby &&
                                    _mainPlayerJob == job) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      '출전',
                                      style: TextStyle(
                                        color: Colors.black,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // 메인 3컬럼 레이아웃 (좌: 상반신 캐릭터+메탈 스탯 | 중앙: 은빛 덱 프레임 | 우: 원형 출격 버튼)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // [LEFT COLUMN] 캐릭터 상반신 + 하단 오버레이 스탯 박스 (원작 구도)
                        Expanded(
                          flex: 4,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                bottom: 86,
                                child: Image.asset(
                                  ArtAssets.jobPortraitPath(_currentJob),
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomCenter,
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 8,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color(0xFF8E94A0),
                                        Color(0xFF474C57),
                                        Color(0xFF24272E),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.grey.shade300,
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.6,
                                        ),
                                        blurRadius: 10,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.shield,
                                                color: _currentJob.color,
                                                size: 24,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                _currentJob.label,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w900,
                                                  shadows: [
                                                    Shadow(blurRadius: 4),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                colors: [
                                                  Color(0xFFFFD54F),
                                                  Color(0xFFFF6F00),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                              border: Border.all(
                                                color: Colors.white,
                                              ),
                                            ),
                                            child: const Text(
                                              'DECK RANK SS',
                                              style: TextStyle(
                                                color: Colors.black,
                                                fontWeight: FontWeight.w900,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _buildStatRow(
                                                    'HP',
                                                    _calculateStat(
                                                      _currentJob,
                                                      'HP',
                                                    ).toString(),
                                                    Colors.greenAccent,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: _buildStatRow(
                                                    '물리대미지',
                                                    _calculateStat(
                                                      _currentJob,
                                                      'PHYSICAL',
                                                    ).toString(),
                                                    Colors.orangeAccent,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const Divider(
                                              color: Colors.white24,
                                              height: 8,
                                            ),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _buildStatRow(
                                                    '마법대미지',
                                                    _calculateStat(
                                                      _currentJob,
                                                      'MAGIC',
                                                    ).toString(),
                                                    Colors.purpleAccent,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: _buildStatRow(
                                                    '회복량',
                                                    _calculateStat(
                                                      _currentJob,
                                                      'HEAL',
                                                    ).toString(),
                                                    Colors.lightBlueAccent,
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
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 10),

                        // [CENTER COLUMN] 원작 은빛 메탈릭 프레임 + 1 LEADER + 3x3 GRID
                        Expanded(
                          flex: 5,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFF9EA4B0),
                                  Color(0xFF4A505C),
                                  Color(0xFF282B33),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.grey.shade200,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                // 상단 덱 이름 배지 ('용병 덱1')
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1A1C22),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white54),
                                  ),
                                  child: Text(
                                    '${_currentJob.label} 덱1',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                // 1. LEADER 슬롯 (상단 배너 카드)
                                GestureDetector(
                                  onTap: () => _showCardSwapModal(0),
                                  onLongPress: leaderCard != null
                                      ? () => _openCardDetail(
                                          leaderCard,
                                          isLeader: true,
                                        )
                                      : null,
                                  onSecondaryTap: leaderCard != null
                                      ? () => _openCardDetail(
                                          leaderCard,
                                          isLeader: true,
                                        )
                                      : null,
                                  child: Container(
                                    width: double.infinity,
                                    height: 64,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF3A3A46),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Colors.amber,
                                        width: 2,
                                      ),
                                    ),
                                    child: leaderCard == null
                                        ? const Center(
                                            child: Text(
                                              'LEADER 카드 선택',
                                              style: TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                          )
                                        : Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber,
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'LEADER',
                                                  style: TextStyle(
                                                    color: Colors.black,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                                child: SizedBox(
                                                  width: 36,
                                                  height: 46,
                                                  child:
                                                      ArtAssets.buildCardArtImage(
                                                        leaderCard,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: _getAttributeColor(
                                                    leaderCard.attribute,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: Colors.white70,
                                                  ),
                                                ),
                                                child: Text(
                                                  'AP ${leaderCard.cost}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      leaderCard.name,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    Text(
                                                      '파라미터 x 1.5배 보너스',
                                                      style: TextStyle(
                                                        color: Colors
                                                            .amber
                                                            .shade200,
                                                        fontSize: 10,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const Icon(
                                                Icons.autorenew,
                                                color: Colors.white70,
                                                size: 20,
                                              ),
                                            ],
                                          ),
                                  ),
                                ),

                                const SizedBox(height: 8),

                                // 2. 3x3 카드 그리드 (9장) - 가용 영역에 맞춰 비율 자동 조정
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) {
                                      final cellWidth =
                                          (constraints.maxWidth - 12) / 3;
                                      final cellHeight =
                                          (constraints.maxHeight - 12) / 3;
                                      final dynamicAspectRatio = cellHeight > 0
                                          ? (cellWidth / cellHeight).clamp(
                                              0.8,
                                              2.5,
                                            )
                                          : 1.25;

                                      return GridView.builder(
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: 3,
                                              crossAxisSpacing: 6,
                                              mainAxisSpacing: 6,
                                              childAspectRatio:
                                                  dynamicAspectRatio,
                                            ),
                                        itemCount: 9,
                                        itemBuilder: (context, index) {
                                          final cardIndex =
                                              index + 1; // 0번은 Leader
                                          final card =
                                              cardIndex < equipped.length
                                              ? equipped[cardIndex]
                                              : null;

                                          return GestureDetector(
                                            onTap: () =>
                                                _showCardSwapModal(cardIndex),
                                            onLongPress: card != null
                                                ? () => _openCardDetail(card)
                                                : null,
                                            onSecondaryTap: card != null
                                                ? () => _openCardDetail(card)
                                                : null,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: card != null
                                                    ? const Color(0xFF2A2A32)
                                                    : Colors.black26,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: card != null
                                                      ? _getAttributeColor(
                                                          card.attribute,
                                                        )
                                                      : Colors.white24,
                                                  width: card != null
                                                      ? 1.5
                                                      : 1.0,
                                                ),
                                              ),
                                              child: card == null
                                                  ? const Center(
                                                      child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          Icon(
                                                            Icons
                                                                .add_circle_outline,
                                                            color:
                                                                Colors.white38,
                                                            size: 22,
                                                          ),
                                                          SizedBox(height: 2),
                                                          Text(
                                                            '카드 추가',
                                                            style: TextStyle(
                                                              color: Colors
                                                                  .white38,
                                                              fontSize: 10,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    )
                                                  : Stack(
                                                      children: [
                                                        // 카드 오리지널 2D AI 일러스트 배경 + 고대비 그라데이션
                                                        Positioned.fill(
                                                          child: ClipRRect(
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  5,
                                                                ),
                                                            child: Stack(
                                                              fit: StackFit
                                                                  .expand,
                                                              children: [
                                                                ArtAssets.buildCardArtImage(
                                                                  card,
                                                                  dimOpacity:
                                                                      0.35,
                                                                ),
                                                                DecoratedBox(
                                                                  decoration: BoxDecoration(
                                                                    gradient: LinearGradient(
                                                                      begin: Alignment
                                                                          .topCenter,
                                                                      end: Alignment
                                                                          .bottomCenter,
                                                                      colors: [
                                                                        Colors.black.withValues(
                                                                          alpha:
                                                                              0.60,
                                                                        ),
                                                                        Colors.black.withValues(
                                                                          alpha:
                                                                              0.50,
                                                                        ),
                                                                        Colors.black.withValues(
                                                                          alpha:
                                                                              0.90,
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        // AP 코스트 배지 (좌상단)
                                                        Positioned(
                                                          top: 4,
                                                          left: 4,
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 5,
                                                                  vertical: 2,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: _getAttributeColor(
                                                                card.attribute,
                                                              ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    10,
                                                                  ),
                                                              border: Border.all(
                                                                color: Colors
                                                                    .white70,
                                                                width: 0.9,
                                                              ),
                                                            ),
                                                            child: Text(
                                                              '${card.cost} AP',
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 10,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                            ),
                                                          ),
                                                        ),

                                                        // 우상단: [X] 제거(해제) 버튼
                                                        Positioned(
                                                          top: 2,
                                                          right: 2,
                                                          child: GestureDetector(
                                                            behavior:
                                                                HitTestBehavior
                                                                    .opaque,
                                                            onTap: () {
                                                              setState(() {
                                                                equipped
                                                                    .removeAt(
                                                                      cardIndex,
                                                                    );
                                                              });
                                                              SoundService()
                                                                  .playSfx(
                                                                    SfxType
                                                                        .click,
                                                                  );
                                                              GameSaveService()
                                                                  .saveDeck(
                                                                    _currentJob,
                                                                    equipped,
                                                                  );
                                                            },
                                                            child: Container(
                                                              padding:
                                                                  const EdgeInsets.all(
                                                                    2,
                                                                  ),
                                                              decoration:
                                                                  const BoxDecoration(
                                                                    color: Colors
                                                                        .redAccent,
                                                                    shape: BoxShape
                                                                        .circle,
                                                                  ),
                                                              child: const Icon(
                                                                Icons.close,
                                                                color: Colors
                                                                    .white,
                                                                size: 13,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        if (_protectedCardIds
                                                            .contains(card.id))
                                                          const Positioned(
                                                            bottom: 4,
                                                            right: 4,
                                                            child: Icon(
                                                              Icons.lock,
                                                              color: Color(
                                                                0xFFFFD85A,
                                                              ),
                                                              size: 13,
                                                            ),
                                                          ),

                                                        // 카드 이름 & 수치 (고대비 하단/중앙 다크 패널)
                                                        Align(
                                                          alignment: Alignment
                                                              .bottomCenter,
                                                          child: Container(
                                                            width:
                                                                double.infinity,
                                                            margin:
                                                                const EdgeInsets.fromLTRB(
                                                                  3,
                                                                  24,
                                                                  3,
                                                                  3,
                                                                ),
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 4,
                                                                  vertical: 4,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  const Color(
                                                                    0xCC0C0F18,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    4,
                                                                  ),
                                                              border: Border.all(
                                                                color: Colors
                                                                    .white12,
                                                                width: 0.7,
                                                              ),
                                                            ),
                                                            child: Column(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .center,
                                                              children: [
                                                                Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    if (card
                                                                        .rarity
                                                                        .isNotEmpty)
                                                                      Container(
                                                                        margin: const EdgeInsets.only(
                                                                          bottom:
                                                                              2,
                                                                          right:
                                                                              3,
                                                                        ),
                                                                        padding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              4,
                                                                          vertical:
                                                                              1,
                                                                        ),
                                                                        decoration: BoxDecoration(
                                                                          color:
                                                                              card.rarity == 'MR'
                                                                              ? Colors.pink.shade800
                                                                              : (card.rarity == 'UR'
                                                                                    ? Colors.amber.shade900
                                                                                    : (card.rarity == 'SR' ? Colors.purple.shade900 : Colors.blueGrey.shade800)),
                                                                          borderRadius:
                                                                              BorderRadius.circular(
                                                                                3,
                                                                              ),
                                                                        ),
                                                                        child: Text(
                                                                          card.rarity,
                                                                          style: TextStyle(
                                                                            color:
                                                                                (card.rarity == 'MR' || card.rarity == 'UR')
                                                                                ? Colors.amberAccent
                                                                                : Colors.white,
                                                                            fontSize:
                                                                                8.5,
                                                                            fontWeight:
                                                                                FontWeight.bold,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    Container(
                                                                      margin: const EdgeInsets.only(
                                                                        bottom:
                                                                            2,
                                                                        right:
                                                                            3,
                                                                      ),
                                                                      padding: const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            4,
                                                                        vertical:
                                                                            1,
                                                                      ),
                                                                      decoration: BoxDecoration(
                                                                        color: _getAttributeColor(
                                                                          card.attribute,
                                                                        ),
                                                                        borderRadius:
                                                                            BorderRadius.circular(
                                                                              3,
                                                                            ),
                                                                      ),
                                                                      child: Text(
                                                                        '${card.attribute.label}속성',
                                                                        style: const TextStyle(
                                                                          color:
                                                                              Colors.white,
                                                                          fontSize:
                                                                              8.5,
                                                                          fontWeight:
                                                                              FontWeight.bold,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    if (card
                                                                        .isCommon)
                                                                      Container(
                                                                        margin: const EdgeInsets.only(
                                                                          bottom:
                                                                              2,
                                                                        ),
                                                                        padding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              3,
                                                                          vertical:
                                                                              1,
                                                                        ),
                                                                        decoration: BoxDecoration(
                                                                          color: Colors
                                                                              .teal
                                                                              .shade800,
                                                                          borderRadius:
                                                                              BorderRadius.circular(
                                                                                3,
                                                                              ),
                                                                        ),
                                                                        child: const Text(
                                                                          '공용',
                                                                          style: TextStyle(
                                                                            color:
                                                                                Colors.tealAccent,
                                                                            fontSize:
                                                                                8,
                                                                            fontWeight:
                                                                                FontWeight.bold,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                  ],
                                                                ),
                                                                Text(
                                                                  card.name,
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                  maxLines: 2,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: const TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                    fontSize:
                                                                        11.5,
                                                                    height:
                                                                        1.15,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w800,
                                                                    shadows: [
                                                                      Shadow(
                                                                        blurRadius:
                                                                            3,
                                                                      ),
                                                                    ],
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  height: 2,
                                                                ),
                                                                Text(
                                                                  '${card.value} · CP ${card.deckCost}',
                                                                  style: TextStyle(
                                                                    color: Colors
                                                                        .amber
                                                                        .shade200,
                                                                    fontSize:
                                                                        10.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .bold,
                                                                  ),
                                                                ),
                                                                if (card.drawBonus >
                                                                    0)
                                                                  Text(
                                                                    '+${card.drawBonus} 드로우',
                                                                    style: const TextStyle(
                                                                      color: Colors
                                                                          .cyanAccent,
                                                                      fontSize:
                                                                          9.5,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                    ),
                                                                  ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(width: 10),

                        // [RIGHT COLUMN] 원작 원형 출격 버튼 + 편성 현황 + 돌아가기
                        Expanded(
                          flex: 2,
                          child: Column(
                            children: [
                              if (!widget.isFromLobby) ...[
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: _isAllDecksReady()
                                      ? () {
                                          SoundService().playSfx(SfxType.click);
                                          GameSaveService().saveAllDecks(
                                            _equippedDecks,
                                          );
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  BattleScreen(
                                                    equippedDecks:
                                                        _equippedDecks,
                                                    initialPlayerJob:
                                                        _mainPlayerJob,
                                                    bossId: widget.bossId,
                                                  ),
                                            ),
                                          );
                                        }
                                      : null,
                                  child: Container(
                                    width: 118,
                                    height: 118,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        center: const Alignment(-0.25, -0.3),
                                        colors: _isAllDecksReady()
                                            ? const [
                                                Color(0xFFFF7043),
                                                Color(0xFFD84315),
                                                Color(0xFF8E0000),
                                              ]
                                            : [
                                                Colors.grey.shade600,
                                                Colors.grey.shade800,
                                              ],
                                      ),
                                      border: Border.all(
                                        color: const Color(0xFFFFD54F),
                                        width: 3.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.check,
                                          color: Colors.white,
                                          size: 32,
                                        ),
                                        const Text(
                                          '레이드 시작',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            shadows: [Shadow(blurRadius: 4)],
                                          ),
                                        ),
                                        Container(
                                          margin: const EdgeInsets.only(top: 2),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            '출전: ${_mainPlayerJob.label}',
                                            style: const TextStyle(
                                              color: Color(0xFFFFE082),
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                // 4직업 메인 플레이어 빠른 선택 배지
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Column(
                                    children: [
                                      const Text(
                                        '플레이 직업 선택',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 3,
                                        runSpacing: 3,
                                        alignment: WrapAlignment.center,
                                        children: JobClass.values.map((job) {
                                          final isMain = _mainPlayerJob == job;
                                          return GestureDetector(
                                            onTap: () => setState(() {
                                              _mainPlayerJob = job;
                                              _currentJob = job;
                                            }),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isMain
                                                    ? job.color
                                                    : const Color(0xFF2B2E38),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: isMain
                                                      ? Colors.amberAccent
                                                      : Colors.white24,
                                                  width: isMain ? 1.2 : 0.7,
                                                ),
                                              ),
                                              child: Text(
                                                job.label,
                                                style: TextStyle(
                                                  color: isMain
                                                      ? Colors.white
                                                      : Colors.white70,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              // 덱 편성 장수 현황
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color:
                                        (equipped.length == 10 &&
                                            !_isDeckCostOver(_currentJob))
                                        ? Colors.greenAccent.withValues(
                                            alpha: 0.6,
                                          )
                                        : Colors.amber.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Builder(
                                  builder: (ctx) {
                                    final currentCp = _currentDeckCost(
                                      _currentJob,
                                    );
                                    const maxCp = CardModel.maxDeckCost;
                                    final cpRatio = (currentCp / maxCp).clamp(
                                      0.0,
                                      1.0,
                                    );
                                    final isOver = currentCp > maxCp;
                                    return Column(
                                      children: [
                                        const Text(
                                          '덱 편성 현황',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${equipped.length} / 10장',
                                          style: TextStyle(
                                            color:
                                                (equipped.length == 10 &&
                                                    !isOver)
                                                ? Colors.greenAccent
                                                : Colors.amber,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                        Text(
                                          equipped.length == 10 && !isOver
                                              ? '편성 완료'
                                              : (isOver ? '코스트 초과!' : '카드 필요'),
                                          style: TextStyle(
                                            color: isOver
                                                ? Colors.redAccent
                                                : (equipped.length == 10
                                                      ? Colors.greenAccent
                                                      : Colors.orangeAccent),
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const Divider(
                                          color: Colors.white12,
                                          height: 1,
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            const Text(
                                              'CP',
                                              style: TextStyle(
                                                color: Colors.white54,
                                                fontSize: 10,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(3),
                                                child: LinearProgressIndicator(
                                                  value: cpRatio,
                                                  backgroundColor:
                                                      Colors.white12,
                                                  valueColor:
                                                      AlwaysStoppedAnimation<
                                                        Color
                                                      >(
                                                        isOver
                                                            ? Colors.redAccent
                                                            : (cpRatio > 0.8
                                                                  ? Colors.amber
                                                                  : Colors
                                                                        .indigoAccent),
                                                      ),
                                                  minHeight: 8,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              '$currentCp / $maxCp',
                                              style: TextStyle(
                                                color: isOver
                                                    ? Colors.redAccent
                                                    : Colors.white70,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 8),

                              if (!widget.isFromLobby) ...[
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: Colors.amberAccent.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    '약점 추천: ${_targetBoss.recommendedWeaknessAttributes.map((a) => a.label).join(' · ')}',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                              ElevatedButton.icon(
                                key: const Key('batch_deck_edit_button'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.indigo.shade700,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(34),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: () {
                                  SoundService().playSfx(SfxType.click);
                                  _showCardSwapModal(
                                    equipped.length,
                                    isBatchMode: true,
                                  );
                                },
                                icon: const Icon(
                                  Icons.playlist_add_check,
                                  size: 16,
                                ),
                                label: const Text(
                                  '일괄 편성',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              // 추천 덱 방식 선택 토글 (신규 직업·빌드업 vs 기존 약점·화력)
                              Container(
                                key: const Key('recommended_strategy_toggle'),
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Row(
                                  children: RecommendedDeckStrategy.values.map((
                                    s,
                                  ) {
                                    final isSelected =
                                        _recommendedStrategy == s;
                                    return Expanded(
                                      child: Tooltip(
                                        message: s.description,
                                        child: GestureDetector(
                                          key: Key('strategy_btn_${s.name}'),
                                          onTap: () {
                                            SoundService().playSfx(
                                              SfxType.click,
                                            );
                                            setState(() {
                                              _recommendedStrategy = s;
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 4,
                                              horizontal: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? (s ==
                                                            RecommendedDeckStrategy
                                                                .balancedBuildup
                                                        ? Colors.teal.shade700
                                                        : Colors.amber.shade800)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              s ==
                                                      RecommendedDeckStrategy
                                                          .balancedBuildup
                                                  ? '빌드업'
                                                  : '화력(기존)',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: isSelected
                                                    ? Colors.white
                                                    : Colors.white60,
                                                fontSize: 9.5,
                                                fontWeight: isSelected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(height: 4),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blueGrey.shade700,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(32),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: () => _autoFillDeck(_currentJob),
                                child: const Text(
                                  '추천 덱',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (!widget.isFromLobby) ...[
                                const SizedBox(height: 4),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.deepOrange.shade800,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(30),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: _autoFillAllDecks,
                                  child: const Text(
                                    '4인 약점 일괄 추천',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (widget.isFromLobby)
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1E3A8A),
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(50),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      side: BorderSide(
                                        color: Colors.lightBlueAccent.shade100,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context, _equippedDecks);
                                  },
                                  icon: const Icon(Icons.undo, size: 18),
                                  label: const Text(
                                    '돌아가기',
                                    style: TextStyle(
                                      fontSize: 14,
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
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
