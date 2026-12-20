//
//  PasaListStyle.swift
//  simply-track
//
//  Created by Noah on 12/19/26.
//

import SwiftUI

struct PasaListBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Color.pasaBackground)
    }
}

extension View {
    func pasaListBackground() -> some View {
        modifier(PasaListBackgroundModifier())
    }

    func pasaRowBackground() -> some View {
        listRowBackground(Color.pasaCard)
    }
}
