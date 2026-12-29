//
//  AdaptiveLayout.swift
//  DailyDiary
//

import SwiftUI

/// 機種名ではなく、実際に使える大きさからレイアウトを決める。
enum AdaptiveLayout {
    /// UICalendarViewは幅が大きく変わると隣の月が端に残るため、広い画面でもこの幅で止める。
    static let calendarWidth: CGFloat = 360
    /// 一覧の左右の余白(16ずつ)を足した幅
    static let calendarPanelWidth: CGFloat = calendarWidth + 32
    static let minimumEditorMargin: CGFloat = 16
    static let maximumEditorWidth: CGFloat = 680
    static let minimumEditorWidth: CGFloat = 200

    /// 日記とカレンダーを左右に並べられるか。高さも見るのは、横向きの通常のiPhoneを除くため。
    static func showsCalendarBesideEditor(in size: CGSize) -> Bool {
        size.width >= 900 && size.height >= 600
    }

    /// 下の余白がソフトウェアキーボードによるものか。ホームインジケータや、外付けキーボード時の入力補助バーだけなら含めない。
    static func isKeyboardShown(bottomInset: CGFloat) -> Bool {
        bottomInset > 120
    }

    /// 半開きのときは、境目を折り目(中央)に合わせる。
    static func calendarPanelWidth(in size: CGSize, isPartiallyFolded: Bool) -> CGFloat {
        isPartiallyFolded ? size.width / 2 : calendarPanelWidth
    }

    /// 入力欄の左右の余白。
    /// iPadはシステムの余白にユーザー設定を足す従来の計算のまま。それ以外では最小余白と最大幅を加味する。
    static func editorInset(
        containerWidth: CGFloat,
        systemInset: CGFloat,
        userInset: CGFloat,
        isPad: Bool
    ) -> CGFloat {
        let base = isPad
            ? systemInset
            : max(systemInset, minimumEditorMargin, (containerWidth - maximumEditorWidth) / 2)
        // 広い画面で決めた余白が、狭い画面で入力欄をつぶさないようにする。
        let limit = max(0, (containerWidth - minimumEditorWidth) / 2)
        return min(base + userInset, limit)
    }
}

@available(iOS 27.1, *)
private struct VerticalToolbarObserver: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var edge
    let action: (Bool) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: edge != nil, initial: true) { _, isVertical in
            action(isVertical)
        }
    }
}

extension View {
    /// ツールバーが画面の横に縦向きで表示されているかを通知する。対応していないOSでは何もしない。
    @ViewBuilder
    func onVerticalToolbarChange(_ action: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 27.1, *) {
            modifier(VerticalToolbarObserver(action: action))
        } else {
            self
        }
    }

    /// 折りたたみ端末が半開きかどうかを通知する。対応していないOSでは何もしない。
    @ViewBuilder
    func onPartialFoldChange(_ action: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 27.1, *) {
            onHingeChange { _, context in
                action(context.hinge?.status == .partiallyOpen)
            }
        } else {
            self
        }
    }
}
