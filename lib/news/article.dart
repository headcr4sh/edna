import 'package:edna/network/remote_image.dart';

class Article {
  final String title;
  final String date;
  final String content;

  /// Where the article can be read on the web, if it can.
  final String? url;

  /// What kind of article it is, e.g. a game version (`4.5.0.0`).
  final String? tag;

  /// The picture of the article, e.g. a Galnet image.
  final RemoteImage? image;

  Article({
    required this.title,
    required this.date,
    required this.content,
    this.url,
    this.tag,
    this.image,
  });

  factory Article.fromJson(Map<String, dynamic> json) {
    return Article(
      title: json['title'] as String,
      date: json['date'] as String,
      content: json['content'] as String,
    );
  }

  @override
  String toString() {
    return '[$date] $title';
  }
}
