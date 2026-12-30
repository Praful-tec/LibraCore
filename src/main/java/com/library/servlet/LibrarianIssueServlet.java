package com.library.servlet;

import com.library.service.IssueService;
import com.library.util.AuditLog;

import jakarta.servlet.annotation.WebServlet;
import jakarta.servlet.http.*;
import jakarta.servlet.ServletException;

import java.io.IOException;

@WebServlet("/librarian/issues/issue")
public class LibrarianIssueServlet extends BaseServlet {

    @Override
    protected void doPost(HttpServletRequest request,
                      HttpServletResponse response)
        throws ServletException, IOException {

        HttpSession session = request.getSession(false);

        Long librarianId = session == null
                ? null
                : (Long) session.getAttribute("userId");

        long bookId = -1;

        try {

            // Verify librarian role
            if (session == null
                    || !"LIBRARIAN".equals(session.getAttribute("role"))
                    && !"ADMIN".equals(session.getAttribute("role"))) {

                response.sendError(HttpServletResponse.SC_FORBIDDEN);
                return;
            }

            // Get selected book and member
            bookId = paramId(request, "bookId");

            long memberId = paramId(request, "memberId");

            // Issue book through service layer
            long issueId = service(IssueService.class).issueForMember(
                    bookId,
                    memberId,
                    librarianId
            );

            // Success message
            flash(request,
                    "Book successfully issued to the selected member. "
                    + "The due date is 14 days from today.");

            response.sendRedirect(
                    request.getContextPath() + "/librarian/issues"
            );

        } catch (RuntimeException e) {

            // Record unsuccessful attempt
            AuditLog.record(
                    librarianId,
                    "BOOK_ISSUE",
                    "BOOK",
                    bookId < 0 ? null : Long.toString(bookId),
                    false
            );

            error(request, response, e);
        }
    }
}