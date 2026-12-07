# Effective Dart 공식 가이드 체크리스트

공식 `https://dart.dev/effective-dart`의 4개 영역(Style, Documentation, Usage, Design)을 요약한 기준표입니다.

## 용어 강도 구분
- **DO**: 거의 모든 상황에서 반드시 따라야 하는 필수 규칙
- **DON'T**: 피해야 할 잘못된 관행
- **PREFER**: 합당한 사유가 없는 한 따르는 것을 권장하는 규칙
- **AVOID**: 가독성·설계 저하를 유발하므로 가급적 피해야 하는 규칙
- **CONSIDER**: 상황에 따라 고려할 선택적 규칙

---

## 1. Style (스타일)
- **DO** 타입(class, enum, typedef, mixin, extension, type parameter)은 `UpperCamelCase` 사용
- **DO** 클래스 멤버, 최상위 변수, 매개변수, 네임드 파라미터는 `lowerCamelCase` 사용
- **DO** 파일명, 디렉터리명, 라이브러리명, import prefix는 `lowercase_with_underscores` 사용
- **DO** `dart:` → `package:` → 상대 경로 순으로 `import` 정렬, 각 그룹 내 알파벳 정렬 (`directives_ordering`)
- **DO** 모든 제어문(`if`, `else`, `for`, `while`)에 중괄호(`{}`) 사용 (`curly_braces_in_flow_control_structures`)
- **DO** `dart format` 포맷 준수 및 한 줄 80자 내외 유지
- **PREFER** 단일 인용부호(`'...'`) 사용 (`prefer_single_quotes`)
- **PREFER** 생성자에서 `super.` 파라미터 활용 (`use_super_parameters`)
- **DO** Flutter 위젯 생성자에서 `child` / `children` 인자를 마지막에 배치 (`sort_child_properties_last`)

## 2. Documentation (문서화)
- **DO** 문장 형태로 주석 작성 (첫 글자 대문자/명확한 서술, 마침표 등 문장부호 마무리)
- **DON'T** 문서화에 블록 주석(`/* ... */`) 사용 금지 (임시 주석 처리 전용)
- **DO** 공개 API, 클래스, 메서드, 주요 필드에 `///` 문서 주석(doc comment) 작성
- **DO** 문서 주석 첫 줄은 한 문장 요약으로 시작
- **DO** 스코프 내 식별자/매개변수는 대괄호(`[identifier]`)로 참조
- **PREFER** 변수·getter·setter·타입 문서는 명사구로 시작, 메서드는 3인칭/명령조로 일관성 있게 작성
- **PREFER** 코드 스니펫이나 표현식은 백틱(`` ` ``)으로 감싸기

## 3. Usage (사용법)
- **PREFER** 재할당되지 않는 지역 변수에 `final` 선언 (`prefer_final_locals`, `prefer_final_in_for_each`)
- **PREFER** 가능한 모든 곳에 `const` 생성자 및 선언 사용 (`prefer_const_constructors`, `prefer_const_declarations`)
- **DON'T** 변수를 `null`로 불필요하게 명시 초기화하지 않기
- **DO** `List()`/`Map()` 생성자 대신 컬렉션 리터럴(`[...]`, `{...}`) 사용
- **PREFER** `.length == 0` / `.length != 0` 대신 `.isEmpty` / `.isNotEmpty` 사용
- **DO** `async` 함수 내 모든 `Future` 호출은 `await`하거나 의도적 미대기 시 `dart:async`의 `unawaited(...)`로 명시 (`unawaited_futures`)
- **PREFER** 불필요한 람다 래핑 제거 (`unnecessary_lambdas`)
- **AVOID** 기본값과 동일한 인자 중복 전달 (`avoid_redundant_argument_values`)
- **AVOID** `on` 절 없는 무분별한 `catch (e)` 지양 (필요 시 구체적 예외 타입 `on Exception` 명시)

## 4. Design (설계)
- **AVOID** 보편적이지 않은 약어 사용 (`numPages` 대신 `pageCount`)
- **PREFER** 가장 설명적인 명사를 식별자 마지막에 배치
- **CONSIDER** 호출 시 문장처럼 읽히도록 명명 (`errors.isEmpty`)
- **PREFER** 값을 계산해 반환하는 메서드는 동사구/명사구, 부수 효과를 일으키는 메서드는 명령형 동사구 사용
- **DO** 반환 타입 항상 명시 (`always_declare_return_types`), `void` 함수에서 `null` 반환 금지 (`avoid_returning_null_for_void`)
- **AVOID** 클로저 매개변수에 불필요한 타입 표기 (`avoid_types_on_closure_parameters`)
- **PREFER** 상수 클래스 집합 대신 `enum` 활용 (`use_enums`)

---

## 프로젝트 `analysis_options.yaml` 매핑 표

| Effective Dart 영역 | 활성화된 Linter 규칙 |
| :--- | :--- |
| **Style** | `directives_ordering`, `prefer_single_quotes`, `curly_braces_in_flow_control_structures`, `always_declare_return_types`, `sort_child_properties_last`, `use_super_parameters` |
| **Usage** | `prefer_final_locals`, `prefer_final_in_for_each`, `prefer_const_constructors`, `prefer_const_declarations`, `prefer_is_empty`, `prefer_is_not_empty`, `unawaited_futures`, `unnecessary_lambdas`, `avoid_redundant_argument_values` |
| **Design** | `avoid_returning_null_for_void`, `avoid_types_on_closure_parameters`, `use_enums` |
