/// What the person has set on the prompt so far: both on, as the design has them, until they change one.
struct PromptChoice: Equatable {
  var control = true
  var remember = true
}
