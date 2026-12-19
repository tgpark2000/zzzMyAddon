# zzzMyAddon

**월드 오브 워크래프트: 클래식(포에버, Interface 16001)** 환경에서 **게임패드(컨트롤러) 모드**를 사용할 때 발생하는 UI 조작 불편함과 기존 애드온들과의 충돌을 줄이기 위해 제작한 개인용 경량 통합 애드온입니다.

이 애드온은 Google 무료 모델인 제미나이를 이용하여 제작하였습니다

## 모듈 구성 및 외부 애드온 의존성 (Dependencies & License)

* **`zzzMyAddon_QuestTracker` (현재 지역 퀘스트 추적기)**:
  * 본 모듈은 **Questie**가 별도로 설치되어 있어야 정상 작동합니다(`## Dependencies: zzzMyAddon, Questie`).
  * Questie의 데이터베이스 파일을 직접 내장하거나 수정하여 재배포하지 않고, 클라이언트 환경에서 Questie의 공개 API(`QuestieDB`, `ZoneDB`)를 런타임에 호출하여 현재 위치의 수행·완료 퀘스트만 필터링합니다.
  * 연동된 **Questie**의 저작권 및 라이선스(GPL-3.0)는 원저작자인 Questie 팀에 귀속됩니다.
