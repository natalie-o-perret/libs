pub type Error {
  NotFile
  MissingTool(String)
  ToolFailed(String)
  TimedOut
  TooLarge
  InvalidMedia
  NoVideo
  NoAudio
  InvalidListing
  InvalidIndex
  InvalidArguments
}
