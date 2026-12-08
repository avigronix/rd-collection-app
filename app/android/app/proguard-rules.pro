# Release build ke shrinker (R8) ke niyam. Flutter ye file apne aap padhta hai.
# Aadhaar scan sirf Latin (English) text padhta hai; ML Kit ke Chinese/Hindi/Japanese/Korean
# hisse app me nahi hain, unki chetavani band:
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
