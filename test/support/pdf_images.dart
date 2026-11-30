import 'dart:io';

import 'package:flutter/widgets.dart';

/// Um arquivo de `test/fixtures/images/` (feitos por
/// `tool/make_image_fixtures.py`).
File imageFixture(String name) => File('test/fixtures/images/$name');

MemoryImage fixtureImage(String name) => MemoryImage(imageFixture(name).readAsBytesSync());
