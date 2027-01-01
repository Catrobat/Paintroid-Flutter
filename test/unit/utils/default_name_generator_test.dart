import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/utils/default_name_generator.dart';

void main() {
  group('normalizeNumberedName', () {
    test('returns lowercase normalized name for matching entries', () {
      expect(
        normalizeNumberedName(prefix: 'image', rawName: 'image1'),
        'image1',
      );
      expect(
        normalizeNumberedName(prefix: 'image', rawName: 'IMAGE12'),
        'image12',
      );
      expect(
        normalizeNumberedName(prefix: 'image', rawName: '  Image3  '),
        'image3',
      );
    });

    test('returns null for non-matching names and invalid numbers', () {
      final invalidNames = [
        '',
        '   ',
        'image',
        'image0',
        'image01',
        'image-1',
        'image1_copy',
        'my_image1',
        'image1.jpg',
        'cat',
        'image99999999999999999999999999999',
      ];
      for (final name in invalidNames) {
        expect(
          normalizeNumberedName(prefix: 'image', rawName: name),
          isNull,
          reason: 'Expected "$name" not to match',
        );
      }
    });

    test('escapes regex metacharacters in prefix', () {
      expect(
        normalizeNumberedName(prefix: 'img.v1+', rawName: 'img.v1+2'),
        'img.v1+2',
      );
      expect(
        normalizeNumberedName(prefix: 'img.v1+', rawName: 'imgXv112'),
        isNull,
      );
    });
  });

  group('collectUsedNumbers', () {
    test('returns deduplicated positive numbers case-insensitively', () {
      expect(
        collectUsedNumbers(
          prefix: 'project',
          existingNames: const [
            'project1',
            'PROJECT1',
            '  Project3  ',
            'project12',
          ],
        ),
        {1, 3, 12},
      );
    });

    test('ignores invalid names, leading zeros, and overflowing numbers', () {
      expect(
        collectUsedNumbers(
          prefix: 'project',
          existingNames: const [
            '',
            '   ',
            'project',
            'project0',
            'project01',
            'project-1',
            'project1_copy',
            'my_project1',
            'project1.catrobat-image',
            'project99999999999999999999999999999',
          ],
        ),
        isEmpty,
      );
    });
  });

  group('generateNextAvailableName', () {
    test('returns prefix1 when existing names are empty', () {
      expect(
        generateNextAvailableName(prefix: 'project', existingNames: const []),
        'project1',
      );
      expect(
        generateNextAvailableName(prefix: 'image', existingNames: const []),
        'image1',
      );
    });

    test('returns prefix2 when only prefix1 exists', () {
      expect(
        generateNextAvailableName(
          prefix: 'project',
          existingNames: const ['project1'],
        ),
        'project2',
      );
    });

    test('returns next integer for consecutive names', () {
      expect(
        generateNextAvailableName(
          prefix: 'project',
          existingNames: const ['project1', 'project2', 'project3'],
        ),
        'project4',
      );
    });

    test('fills smallest unused gap in middle', () {
      expect(
        generateNextAvailableName(
          prefix: 'project',
          existingNames: const ['project1', 'project3'],
        ),
        'project2',
      );
    });

    test('returns prefix1 when prefix1 is missing', () {
      expect(
        generateNextAvailableName(
          prefix: 'image',
          existingNames: const ['image2', 'image3'],
        ),
        'image1',
      );
    });

    test('handles unordered entries', () {
      expect(
        generateNextAvailableName(
          prefix: 'image',
          existingNames: const ['image5', 'image2', 'image1'],
        ),
        'image3',
      );
    });

    test('deduplicates repeated entries', () {
      expect(
        generateNextAvailableName(
          prefix: 'image',
          existingNames: const ['image1', 'image1', 'image2'],
        ),
        'image3',
      );
    });

    test('matches existing names case-insensitively', () {
      expect(
        generateNextAvailableName(
          prefix: 'image',
          existingNames: const ['IMAGE1', 'Image2'],
        ),
        'image3',
      );
    });

    test('compares numbers numerically rather than lexicographically', () {
      final names = List.generate(10, (index) => 'image${index + 1}');
      expect(
        generateNextAvailableName(prefix: 'image', existingNames: names),
        'image11',
      );
    });

    test('ignores non-matching names and overflowing suffixes', () {
      expect(
        generateNextAvailableName(
          prefix: 'image',
          existingNames: const [
            'image',
            'image0',
            'image01',
            'image-1',
            'image1_copy',
            'my_image1',
            'image1.jpg',
            'image99999999999999999999999999999',
          ],
        ),
        'image1',
      );
    });

    test('trims surrounding whitespace when matching existing names', () {
      expect(
        generateNextAvailableName(
          prefix: 'project',
          existingNames: const ['  project1  '],
        ),
        'project2',
      );
    });
  });
}
