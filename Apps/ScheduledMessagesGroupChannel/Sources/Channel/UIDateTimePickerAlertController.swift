//
//  UIDateTimePickerAlertController.swift
//  ScheduledMessagesGroupChannel
//
//  Created by Mihai Moisanu on 20.12.2022.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit

extension UIAlertController{
    
    convenience init(title:String, onDateSelected: @escaping (Date) -> Void){
        self.init(title: title, message: nil, preferredStyle: .actionSheet)
        let datePicker = UIDatePicker()
        // With the default settings of the application, the server accepts a time from 5 minutes to 30 days later.
        datePicker.minimumDate = Date().addingTimeInterval(6 * 60)
        datePicker.maximumDate = Date().addingTimeInterval(30 * 24 * 60 * 60)
        datePicker.date = datePicker.minimumDate ?? Date()
        datePicker.locale = .current
        datePicker.preferredDatePickerStyle = .wheels
        
        view.addSubview(datePicker)
        addAction(UIAlertAction(title: "Done", style: .cancel, handler: { action in
            onDateSelected(datePicker.date)
        }))
        view.heightAnchor.constraint(equalToConstant: 300).isActive = true
        
        datePicker.translatesAutoresizingMaskIntoConstraints = false
        datePicker.topAnchor.constraint(equalTo: view.topAnchor, constant: 15).isActive = true
        datePicker.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -50).isActive = true
        datePicker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0).isActive = true
        datePicker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0).isActive = true
    }
    
}
