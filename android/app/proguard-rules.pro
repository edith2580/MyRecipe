# 릴리즈(R8) 축소 시 유지할 규칙.
# Flutter 와 각 플러그인이 필요한 규칙은 자체적으로 포함하므로 여기에는 앱 전용 규칙만 둔다.

# Flutter 엔진이 참조하는 Play Core(지연 컴포넌트) 클래스는 이 앱에서 쓰지 않는다.
-dontwarn com.google.android.play.core.**
