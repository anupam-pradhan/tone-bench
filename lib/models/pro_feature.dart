/// Everything that needs Pro. The Pro page shows exactly this list, so the
/// offer always matches what is locked.
enum ProFeature {
  averagedSweeps('Averaged sweeps', 'Combine several positions into one steadier result'),
  projects('Projects', 'Group measurements by room or speaker, with notes'),
  beforeAfter('Before and after', 'See what an EQ or room change did'),
  report('PDF report', 'Share one page with the chart and results'),
  autoEq('Automatic EQ', 'Turn a sweep into settings for your equalizer or a convolution filter'),
  reliability('Reliability shading', 'See which parts of a sweep the room noise makes uncertain'),
  ownTarget('Your own target line', 'Load a target curve from a text file'),
  recording('Record and replay', 'Capture live sound and look at it again later'),
  audioFiles('Audio files', 'Open MP3, M4A, FLAC, OGG and WAV files on the charts'),
  frdExport('FRD export', 'Use sweeps in speaker design software');

  const ProFeature(this.title, this.description);
  final String title;
  final String description;
}
