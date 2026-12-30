package com.library.servlet;

import com.library.service.IssueService;
import com.library.service.BookService;
import com.library.service.UserService;

import jakarta.servlet.ServletException;
import jakarta.servlet.annotation.WebServlet;
import jakarta.servlet.http.*;

import java.io.IOException;

@WebServlet("/librarian/issues")
public class LibrarianIssueListServlet extends BaseServlet {

    @Override
    protected void doGet(HttpServletRequest q, HttpServletResponse s)
            throws ServletException, IOException {

        try {

            // Existing transaction records
            q.setAttribute(
                    "issues",
                    service(IssueService.class).all()
            );

            q.setAttribute(
                    "overdue",
                    service(IssueService.class).overdue()
            );

            // Available books will be displayed in the dropdown
            q.setAttribute(
                    "books",
                    service(BookService.class).all()
            );

            // Registered students will be displayed in the dropdown
            q.setAttribute(
                    "members",
                    service(UserService.class).getStudents()
            );
                takeFlash(q);
            // Forward to librarian circulation page
            q.getRequestDispatcher(
                    "/WEB-INF/views/librarian/issues.jsp"
            ).forward(q, s);

        } catch (RuntimeException e) {
            error(q, s, e);
        }
    }
}