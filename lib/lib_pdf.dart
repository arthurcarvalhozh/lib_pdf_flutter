/// PDF feito com widgets do Flutter.
///
/// O relatório é uma árvore de widgets comum; a lib monta, mede e pinta essa
/// árvore direto em PDF, em vetor e com texto real.
library;

export 'src/charts/graph_axis.dart' show GraphAxis;
export 'src/charts/graph_card.dart' show GraphCard, GraphCardStyle;
export 'src/charts/graph_style.dart' show GraphStroke, LineGraphStyle;
export 'src/charts/line_graph.dart' show LineGraph;
export 'src/charts/line_series.dart' show LineSeries;
export 'src/document/page_format.dart' show PdfPageFormat;
export 'src/document/pdf_build_result.dart' show PdfBuildResult;
export 'src/text/pdf_font.dart' show PdfFont;
export 'src/widgets/flow_control.dart' show KeepTogether, KeepWithNext, PageBreak, RepeatOnEachPage;
export 'src/render/errors.dart' show PdfBuildException;
export 'src/widgets/multi_page.dart' show MultiPage, PdfPageFrameBuilder, PdfPageInfo, PdfSection, SinglePage;
export 'src/widgets/pdf_document.dart' show PdfDocument;
