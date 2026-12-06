---
name: effective-dart-vibe-coding
description: >-
  공식 Effective Dart(Style, Documentation, Usage, Design) 4대 가이드를 기준으로
  Dart/Flutter 코드를 바이브 코딩하고 반복 검수·개선하는 스킬입니다.
  Dart/Flutter 코드 작성, 리팩터링, 코드 품질 검수 또는 Effective Dart 검증 요청 시 사용하세요.
---

# Effective Dart 기반 바이브 코딩 스킬

이 스킬은 공식 `dart.dev/effective-dart` 가이드라인(Style · Documentation · Usage · Design)을 기준으로 Dart/Flutter 코드를 일관되고 안전하며 관용적으로 작성·검수하기 위한 워크플로우입니다.

---

## 시각적 활성화 표시 프로토콜 (필수)

이 스킬이 발동되거나 검수를 수행할 때는 **반드시** 아래 시각적 배너를 응답 및 검수 로그에 출력해야 합니다.

- **스킬 시작/실행 중 배너**:
  > ⚡ **[SKILL ACTIVE: `effective-dart-vibe-coding`]** Effective Dart(Style · Documentation · Usage · Design) 기준 작업/검수 실행 중

- **스킬 검수 완료 배너**:
  > ✅ **[SKILL COMPLETE: `effective-dart-vibe-coding`]** 총 N회 반복 검수 완료 · 잔여 개선 항목 0건

---

## 작업 및 반복 검수 절차

### 1. 코딩 전 체크리스트 확인
- 새 코드를 작성하거나 수정하기 전에 [Effective Dart 체크리스트](./references/effective_dart_checklist.md)를 확인합니다.
- 4대 원칙 준수:
  1. **Style**: 명명 규칙(`UpperCamelCase`, `lowerCamelCase`, `lowercase_with_underscores`), `directives_ordering`, 제어문 중괄호 필수, `dart format` 준수.
  2. **Documentation**: 공개 타입/멤버에 `///` 문서 주석 사용, 한 문장 요약으로 시작, 식별자 `[name]` 링크, 블록 주석(`/* */`) 문서화 금지.
  3. **Usage**: `final` 우선(`prefer_final_locals`), `const` 활용, 비동기 `Future` 누락 방지(`unawaited_futures`), 리터럴 컬렉션 사용, 화살표 함수(`=>`) 적절히 사용.
  4. **Design**: 약어 지양, 설명적 명사 후치(`pageCount`), 반환값이 `void`인 경우 `null` 반환 금지, `enum` 적극 활용.

### 2. 구현 후 필수 검수 루프 (기억 금지 · 파일 기록)
1. **정적 분석 및 테스트 실행**:
   - `flutter analyze` 실행하여 Effective Dart 기반 린트 위반 사항 전수 수집
   - `flutter test` 실행하여 기능 무결성 확인
2. **감사 로그 파일 기록** (`C:\Users\user\Documents\flutter-test\.agents\audit_log.md`):
   - 기억에 의존하지 않고 **반드시 파일에 기록**합니다.
   - 매 회차마다 아래 항목을 기록합니다:
     - 회차 번호 및 일시
     - 발동한 스킬명 (`effective-dart-vibe-coding`)
     - 총 누적 반복 횟수
     - 남은 개선 항목 개수 및 규칙별 상세 목록
     - 해당 회차에서 수행한 수정 내역 및 검증 결과
3. **무결성 도달 시까지 반복**:
   - 남은 개선 항목이 **0건**이 되고 `flutter analyze` → `No issues found!`, `flutter test` → `All tests passed!`가 될 때까지 수정 → 재검수 → `.agents/audit_log.md` 기록을 반복합니다.
