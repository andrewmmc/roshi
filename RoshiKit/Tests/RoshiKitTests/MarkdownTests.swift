import Testing

@testable import RoshiKit

@Suite struct MarkdownBlockTests {
    @Test func keepsHeadingsParagraphsListsAndCodeSeparate() {
        let blocks = markdownBlocks(
            """
            # Heading

            Paragraph with **bold**.

            - item one
            - item two

            1. first
            2. second

            ```
            print(1)
            ```
            """)
        #expect(
            blocks == [
                MarkdownBlock(kind: .heading(1), text: "Heading"),
                MarkdownBlock(kind: .paragraph, text: "Paragraph with **bold**."),
                MarkdownBlock(kind: .unorderedItem, text: "item one"),
                MarkdownBlock(kind: .unorderedItem, text: "item two"),
                MarkdownBlock(kind: .orderedItem(1), text: "first"),
                MarkdownBlock(kind: .orderedItem(2), text: "second"),
                MarkdownBlock(kind: .code, text: "print(1)"),
            ])
    }

    @Test func treatsAnUnclosedFenceAsCodeAndKeepsBlankLinesOutOfParagraphs() {
        let blocks = markdownBlocks("Before\n\n~~~\nline\n")
        #expect(blocks.first == MarkdownBlock(kind: .paragraph, text: "Before"))
        #expect(blocks.last == MarkdownBlock(kind: .code, text: "line\n"))
    }

    @Test func keepsQuotesRulesTablesAndImagesOutOfParagraphs() {
        let blocks = markdownBlocks(
            """
            > quoted
            > again

            ---

            | Name | Value |
            | --- | --- |
            | a | b |

            ![diagram](https://example.com/a.png)
            """)
        #expect(
            blocks == [
                MarkdownBlock(kind: .quote, text: "quoted\nagain"),
                MarkdownBlock(kind: .rule, text: ""),
                MarkdownBlock(
                    kind: .table,
                    text: "| Name | Value |\n| --- | --- |\n| a | b |"),
                MarkdownBlock(kind: .image(url: "https://example.com/a.png"), text: "diagram"),
            ])
    }

    @Test func keepsNestedListIndentAndImagesThatShareALine() {
        let blocks = markdownBlocks(
            """
            - parent
              - child
            1. first
              2. nested
            """)
        #expect(
            blocks == [
                MarkdownBlock(kind: .unorderedItem, text: "parent"),
                MarkdownBlock(kind: .unorderedItem, text: "child", indent: 1),
                MarkdownBlock(kind: .orderedItem(1), text: "first"),
                MarkdownBlock(kind: .orderedItem(2), text: "nested", indent: 1),
            ])
        #expect(
            markdownInlineSegments("See ![diagram](https://example.com/a.png) here") == [
                .text("See "),
                .image(alt: "diagram", url: "https://example.com/a.png"),
                .text(" here"),
            ])
    }
}
